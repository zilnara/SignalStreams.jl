# TODO: this all has a long way to go, but the basic concept here is that I want to have
#       spec-an-like control over the calculation of a signal spectrum, and then nice plots
#       of the results (especially heatmap based waterfall plots). For now, think of what's
#       here as a sketch of the future with some pretty bad present implementations.
"""
Calculate spectrum analysis for a signal. This includes full support for independent control
of number of frequency bin, resolution bandwidth, video rate, video bandwidth, and sample mode.

It involves 2 main stages of filtering. The first is the frequency analysis itself, performed by
a polyphase channelizer, which sets the number of frequency bins and the resolution bandwidth. The
second is the video filter which is applied to the calculated signal power (or amplitude) in each
frequency bin, and sets the video sampling rate and bandwidth. Finally, the output of the video
filter is decimated using a strategy defined by the "sample mode"; normal, average, min or max.

Some of these steps may be optimized in ways that slightly change the data flow, but that's the
overall concept.
"""
function analyze_spectrum(
    x::SignalStream{T,1},
    points::Int=1024;
    # TODO: separately configurable output frame rate

    rbw::Union{Real,Frequency}=invert_time_unit(inv(x.stream_axis_step)) / points,
    vbw::Union{Real,Frequency}=rbw / 3
) where {T <: Complex}
  energy_detections = _analyze_spectrum_rbw(x, points; rbw)
  _analyze_spectrum_vbw(energy_detections; vbw)
end

"""
Implements the initial frequency-analysis portion of `analyze_spectrum`. This involves
configuring and applying a polyphase channelizer to the signal to achieve the desired
frequency resolution and resolution bandwidth. Typically the resolution bandwidth should
be equal to at least 4/5 the output channel's complex sample rate. The default configuration
is to oversample the output by 2x and set the resolution bandwidth equal to the channel
spacing.

The stream's "stream axis" must be a time axis. The resolution bandwidth may be given either
as a real number, in which case it is taken as the normalized bandwith (where 1.0 equals
the sample rate of the stream), or directly as a frequency.
"""
function _analyze_spectrum_rbw(
    x::SignalStream{T,1},
    channels::Int;

    rbw::Union{Real,Frequency}=1.0/channels,
    oversample::Number=1,
    taps_per_channel::Number=16,
    window::Union{FIRWindow,AbstractVector,Function}=n->FIRWindow(kaiser(n, 3)),
    Tr::Type{<:Union{Real,Complex}}=real(T)
) where {T <: Complex}
  @assert x.stream_axis_step isa Time
  # TODO  support real-valued inputs and produce only the positive half of the spectrum
  # TODO: more control over choice of filter design method
  # TODO: handle gaps in input stream

  # Convert RBW to a normalized frequency for filter design
  if rbw isa Frequency
    rbw = ustrip(NoUnits, rbw * x.stream_axis_step)
  end

  # TODO: suport a multitaper method? (N separate windows, with optionally-weighted average of output power calculation, with DPSS series as default)
  taps = channels * taps_per_channel
  if window isa Function
    window = window(taps)
  end

  if window isa AbstractVector
    window = FIRWindow(window)
  end

  # Select a filter type and design it
  if oversample == 1
    h = Tr.(digitalfilter(Lowpass(rbw), window))
    channelizer = Multirate.Channelizer(T, h, channels)
  elseif isinteger(oversample)
    cutoff = rbw / oversample
    h = Tr.(digitalfilter(Lowpass(cutoff), window))
    throw(ErrorException("TODO: support oversampling in channelizer"))
  else
    oversample_ratio = Rational(oversample)
    if denominator(oversample_ratio <= rational_resample_threshold)
      throw(ErrorException("TODO: support rational resampling in channelizer"))
    else
      throw(ErrorException("TODO: support arbitrary resampling in channelizer"))
    end
  end

  # TODO: configurable envelope detector?
  map(abs2, filt(channelizer, x))
end

function _analyze_spectrum_vbw(
    energy_detections::SignalStream{T,2};

    resample_factor::Real=1.0, # TODO: make it actually work with non-unity rates. It presently does not.
    vbw::Union{Real,Frequency}=invert_time_unit(resample_factor / energy_detections.stream_axis_step / 3),
    taps::Int=255, # TODO: adjust default based on vbw, resample factor, etc
    window::Union{FIRWindow,AbstractVector,Function}=n->FIRWindow(kaiser(n, 3)),
) where {T<:Real}
  if vbw isa Frequency
    vbw = ustrip(NoUnits, vbw * energy_detections.stream_axis_step)
  end

  cutoff = vbw / resample_factor
  if cutoff >= 0.5
    @warn "VBW is too high, results may not be valid" vbw resample_factor cutoff
  end

  if window isa Function
    window = window(taps)
  end

  if window isa AbstractVector
    window = FIRWindow(window)
  end

  h = T.(digitalfilter(Lowpass(cutoff), window))

  # TODO: This is stupid, make something like FIRFilter that can just natively filter multidimensional signals
  rbw_bins = length(energy_detections.other_axes[1])
  f = [FIRFilter(h, resample_factor) for i in 1:rbw_bins]

  # TODO: adjust metadata as needed
  # TODO: adjust start time based on group delay
  # TODO: use a sync stream and explicitly manage filter history
  metadata = energy_detections.metadata
  stream_axis_name = energy_detections.stream_axis_name
  stream_axis_start = energy_detections.stream_axis_start
  stream_axis_step = energy_detections.stream_axis_step * resample_factor
  other_axes = copy(energy_detections.other_axes)
  SignalStream{T,2}(; metadata, stream_axis_name, stream_axis_start, stream_axis_step, other_axes) do ch
    while true
      chunk = try_take_chunk!(energy_detections.stream)
      if ismissing(chunk)
        break
      end

      xs = Array{T,2}(undef, size(chunk))
      for i in 1:rbw_bins
        filt!(@view(xs[i, :]), f[i], @view(chunk[i, :]))
      end
      put!(ch, xs)
    end
  end
end

