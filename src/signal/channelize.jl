
# TODO: Multirate library could use a lot of improvement, modernization, etc...
# TODO: also, we're using a random fork of it that added some stuff. Maybe we should either revert to upstream or work to get stuff upstreamed from that fork

function DSP.filt(state::Multirate.Channelizer, input::Stream{Tx, 1}) where {Tx}
  # TODO: use a sync stream and explicitly manage history
  AsyncStream{Tx, 2}() do out_ch
    min_chunk = length(state.history)
    input = realign_chunks(input, min_chunk; last = :keep)
    
    for chunk in chunks(input)
      if length(chunk) >= min_chunk
        out = DSP.filt(state, chunk)
      else
        padded = similar(chunk, min_chunk)
        padded[1:length(chunk)] = chunk
        padded[length(chunk):end] .= zero(eltype(chunk))
        out = DSP.filt(state, padded)
        out = out[:, 1:length(chunk) ÷ state.Nchannels]
      end

      put!(out_ch, out)
    end
  end
end

DSP.filt(state::Multirate.Channelizer, x::CharacteristicImpedance) = x

function DSP.filt(state::Multirate.Channelizer, input::SignalStream{Tx, 1}) where {Tx}
  stream = filt(state, input.stream)

  metadata = Dict{Symbol, SignalMeta}()
  for (k, v) in pairs(input.metadata)
    metadata[k] = DSP.filt(state, v)
  end

  fs = invert_time_unit(inv(input.stream_axis_step))

  # TODO: adjust stream_axis_start based on group delay of filter?
  SignalStream{Tx, 2}(;
    stream,
    metadata,
    stream_axis_name=input.stream_axis_name,
    stream_axis_start=input.stream_axis_start,
    stream_axis_step=input.stream_axis_step * state.Nchannels,
    other_axes=[Axis{:freq}(fftfreq(state.Nchannels, fs))],
    stream_axis_offset=Ref(input.stream_axis_offset[])
  )
end

export channelize
function channelize(input::SignalStream{Tx, 1}; channels::Int=10, taps::Int=16) where {Tx}
  Tch = Tx <: Quantity ? ustrip(Tx) : Tx
  DSP.filt(Multirate.Channelizer(real(Tch), Tch, channels, taps), input)
end

function channelize(input::Stream{Tx, 1}; channels::Int=10, taps::Int=16) where {Tx}
  Tch = Tx <: Quantity ? ustrip(Tx) : Tx
  DSP.filt(Multirate.Channelizer(real(Tch), Tch, channels, taps), input)
end

function channelize(x::AbstractVector; kwargs...)
  input = convert(SyncStream, x)
  channelize(input; kwargs...)
end

