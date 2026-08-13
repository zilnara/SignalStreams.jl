
# TODO: Multirate library could use a lot of improvement, modernization, etc...
# TODO: also, we're using a random fork of it that added some stuff. Maybe we should either revert to upstream or work to get stuff upstreamed from that fork

DSP.filt(state::Multirate.Channelizer, x::CharacteristicImpedance) = x
DSP.filt(state::Multirate.Channelizer, x::DroppedFrames) = x

function _filter_metadata(state::Multirate.Channelizer, meta::Dict{Symbol, SignalMeta})
  metadata = Dict{Symbol, SignalMeta}()
  for (k, v) in pairs(meta)
    if applicable(DSP.filt, state, v)
      metadata[k] = DSP.filt(state, v)
    end
  end
  metadata
end

function DSP.filt(state::Multirate.Channelizer, input::Stream{Tx, 1}) where {Tx}
  # TODO: use a sync stream and explicitly manage history
  AsyncStream{Tx, 2}() do out_ch
    min_chunk = length(state.history)
    input = realign_chunks(input, min_chunk; last = :zero_pad)
    
    for chunk in chunks(input)
      if chunk isa SignalArray
        # TODO
      elseif chunk isa MetaArray
        chunk_metadata = _filter_metadata(state, getmeta(chunk))
        chunk_data = DSP.filt(state, parent(chunk))
        put!(out_ch, MetaArray(chunk_metadata, chunk_data))
        continue
      end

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


function DSP.filt(state::Multirate.Channelizer, input::SignalStream{Tx, 1}) where {Tx}
  stream = filt(state, input.stream)
  metadata = _filter_metadata(state, input.metadata)

  fs = si_scale(invert_time_unit(inv(input.stream_axis_step)))

  # TODO: adjust stream_axis_start based on group delay of filter?
  SignalStream{Tx, 2}(;
    stream,
    metadata,
    stream_axis_name=input.stream_axis_name,
    stream_axis_start=input.stream_axis_start,
    stream_axis_step=input.stream_axis_step * state.Nchannels,
    other_axes=Union{AbstractVector, Axis}[Axis{:freq}(fftfreq(state.Nchannels, fs))],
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

