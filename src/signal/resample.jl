
function _resampler(
  rate :: Real,
  shape :: Tuple{Vararg{Int}}=Tuple();

  bw :: Real,
  taps_per_phase :: Integer,
  num_phases :: Integer,
  farrow_order :: Integer)

  cutoff = 0.5bw / num_phases
  num_taps = taps_per_phase * num_phases
  taps = Multirate.firdes(num_taps, cutoff, kaiser)
  taps *= num_phases

  if isempty(shape)
    Multirate.FIRFilter(taps, float(rate), num_phases, farrow_order)
  else
    resamplers = Array{Multirate.FIRFilter}(undef, shape)
    for i in eachindex(resamplers)
      resamplers[i] = Multirate.FIRFilter(taps, float(rate), num_phases, farrow_order)
    end
    resamplers
  end
end

function _apply_resampler(
  resampler :: Union{Multirate.FIRFilter, AbstractArray{Multirate.FIRFilter}},
  signal :: AbstractArray{Tx, N};

  dim :: Int = ndims(signal)
) where {Tx <: Number, N}

  if resampler isa Multirate.FIRFilter
    filt(resampler, signal)
  else
    in_sz = size(signal)

    frames_in = in_sz[dim]
    frames_out = Multirate.outputlength(resampler[1], frames_in)

    out_sz = collect(in_sz)
    out_sz[dim] = frames_out
    out_sz = Tuple(out_sz)

    output = Array{Tx, N}(undef, out_sz)

    for i in eachindex(IndexCartesian(), resampler)
      j = collect(Union{Int, Colon}, Tuple(i))
      insert!(j, dim, :)

      x = filt(resampler[i], getindex(signal, j...))
      setindex!(output, x, j...)
    end

    output
  end
end

function _apply_resampler(
  resampler :: Union{Multirate.FIRFilter, AbstractArray{Multirate.FIRFilter}},
  signal :: AbstractArray{Tx};

  dim :: Int = ndims(signal)
) where {Tx <: Quantity}
  _apply_resampler(resampler, ustrip(signal); dim) * unit(Tx)
end

function _apply_resampler(
  resampler :: Union{Multirate.FIRFilter, AbstractArray{Multirate.FIRFilter}},
  signal :: SignalArray{Tx, N};

  dim :: Int = ndims(signal),
  in_offset :: Real = 0,
  out_offset :: Real = 0
) where {Tx <: Union{Number, Quantity}, N}
  raw_result = _apply_resampler(resampler, parent(signal); dim)

  if resampler isa Multirate.FIRFilter
    rate = resampler.kernel.rate
  else
    rate = resampler[1].kernel.rate
  end

  adjusted_axes = collect(getaxis(signal))
  resample_axis = adjusted_axes[dim]
  @assert resample_axis.val isa AbstractRange
  in_t0 = resample_axis.val[1]; in_dt = step(resample_axis.val)
  if in_offset != 0
    in_t0 -= in_offset * in_dt
  end
  out_t0 = in_t0; out_dt = in_dt / rate
  if out_offset != 0
    out_t0 += out_offset * out_dt
  end
  ax_name = AxisArrays.axisname(resample_axis)
  resample_axis = Axis{ax_name}(StepRangeLen(out_t0, out_dt, size(raw_result, dim)))
  adjusted_axes[dim] = resample_axis
  @info "" getaxis(signal) adjusted_axes

  SignalArray(raw_result, adjusted_axes...; getmeta(signal)...)
end

"""
Adjust the frequency of a signal.

This internally uses a polyphase resampling FIR filter, which can introduce some
odd artifacts especially near the Nyquist rate.

TODO: this has a lot of room for improvement, in many ways.
"""
function resample(
  signal :: AbstractArray{Tx, N},
  rate :: Real;

  dim :: Int = N,

  bw :: Real = 1,
  taps_per_phase :: Integer = 24,
  num_phases :: Integer = 32,
  farrow_order :: Integer = 7,
) where {Tx <: Union{Number, Quantity}, N}

  shape = collect(size(signal))
  splice!(shape, dim)
  shape = Tuple(shape)

  resampler = _resampler(rate, shape; bw, taps_per_phase, num_phases, farrow_order)
  _apply_resampler(resampler, signal; dim)
end

function resample!(
  signal :: SignalStream{Tx, N},
  rate :: Real;

  dim :: Int = N,

  bw :: Real = 1,
  taps_per_phase :: Integer = 24,
  num_phases :: Integer = 32,
  farrow_order :: Integer = 7,
) where {Tx <: Number, N}

  shape = collect(map(length, signal.other_axes))
  resampler = _resampler(rate, Tuple(shape); bw, taps_per_phase, num_phases, farrow_order)

  in_offset::Real = 0
  out_offset::Real = 0

  # TODO support offsetting output to compensate filter group delay
  similar(signal; stream_axis_step = signal.stream_axis_step / rate) do ch
    while true
      in_chunk = try_take_chunk!(signal.stream)
      if ismissing(in_chunk)
        break
      end

      out_chunk = _apply_resampler(resampler, in_chunk; dim)
      in_offset += size(in_chunk, N)
      out_offset += size(out_chunk, N)

      put!(ch, out_chunk)
    end
  end

end

