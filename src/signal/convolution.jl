
DEFAULT_FFT_MAX::Int = 65536

# TODO: work out details to make this work as `conv` as well
# TODO: option to limit output to only "interior" bins
function DSP.xcorr(
  u::Stream{Tu, 1},
  v::AbstractArray{Tv,Dv};
  
  nfft::Int=min(DEFAULT_FFT_MAX, DSP.nextfastfft(2size(v, Dv))),
  normalize::Union{Function, Nothing}=nothing
) where {Tu, Tv, Dv}

  @assert iseven(nfft) # TODO: there's a little more bookkeeping to handle odd nfft
  # TODO support >1 dimension convolution. For now I only really care about 1D, but I
  #      do support multiple target patterns (indexed by the extra dims in v)
  # TODO: support for different length `v` arrays, without wasting time processing
  #       all-zero segments of shorter ones
  # TODO: a version that just uses a single big nextfastfft(2N_v-1)-point fft, for cases where that's better

  Tu_strip = Tu <: Quantity ? ustrip(Tu) : Tu
  Tv_strip = Tv <: Quantity ? ustrip(Tv) : Tv
  Tx_strip = complex(float(promote_type(Tu_strip, Tv_strip)))
  conv_unit = unit(Tu) * unit(Tv)
  Tx = typeof(zero(Tx_strip) * conv_unit)
  v = ustrip(v)

  # TODO: should be able to go a bit higher, not sure if it's always a good idea though
  segment_length = div(nfft, 2, RoundUp)

  M_v = collect(size(v))
  N_v = pop!(M_v)

  M_v_all = map(x -> (:), M_v)
  M_v_all_1 = map(x -> 1, M_v)
  v_segments = div(N_v, segment_length, RoundUp)
  v_segment_fft = zeros(Tx_strip, M_v..., nfft, v_segments)
  for i in 0:v_segments-1
    offset = i * segment_length

    # TODO: optimized pad-then-fft
    if offset + segment_length <= N_v
      chunk = v[M_v_all..., offset .+ (1:segment_length)]
      chunk_length = segment_length
    else
      chunk = v[M_v_all..., offset+1 : end]
      chunk_length = size(chunk, Dv)
    end

    v_segment_fft[M_v_all..., 1:chunk_length, i+1] = chunk
  end

  fft!(v_segment_fft, Dv)
  conj!(v_segment_fft)

  AsyncStream{Tx, Dv}() do ch
    i = 0
    # TODO: this is kinda ugly, I should do it with less ugly
    conv_segments = Array{Union{Missing, Array{Tx_strip, Dv}}}(missing, v_segments)
    if u isa SyncStream
      u = convert(AsyncStream, u)
    end
    pushfirst!(u.lookahead, zeros(Tu, N_v-1))
    while true
      u_segment, N_u = take_frames!(u, nfft; overlap=segment_length, incomplete=:zero_pad, return_length=true)
      if ismissing(u_segment)
        break
      end
      N_u = min(N_u, segment_length)
      u_segment = ustrip(u_segment)

      u_segment_fft = fft(u_segment)

      ifft_segments = reshape(u_segment_fft, M_v_all_1..., nfft, 1) .* v_segment_fft
      # TODO: optimized ifft-then-discard; or even optimize out the entire final r2 of the correlation
      ifft!(ifft_segments, Dv)

      for j in 0:v_segments-1
        k = mod(v_segments-1 + i - j, v_segments)

        ifft_segment = ifft_segments[M_v_all..., 1:segment_length, j+1]

        if ismissing(conv_segments[k+1])
          conv_segments[k+1] = ifft_segment
        else
          conv_segments[k+1] += ifft_segment
        end
      end

      j = mod(i,v_segments)
      if i+1 >= v_segments
        out_chunk = conv_segments[j+1]
        if N_u < segment_length
          out_chunk = @view out_chunk[M_v_all..., 1:N_u]
        end

        out_chunk = out_chunk * conv_unit

        if !isnothing(normalize)
          if N_u < segment_length
            u_segment = selectdim(u_segment, 1, 1:N_u)
          end
          out_chunk = normalize(u_segment, out_chunk)
        end

        put!(ch, out_chunk)
      end
      conv_segments[j+1] = missing

      i += 1
    end
  end
end

const XCorrPreservedMetadata = Union{CharacteristicImpedance, AxisOrigin}

xcorr_metadata(u::SignalStream, v::AbstractArray, m::XCorrPreservedMetadata; kwargs...) = m

function xcorr_metadata(u::SignalStream, v::AbstractArray; kwargs...)
  m = Dict{Symbol, SignalMeta}()
  for (meta_key, meta_val) in pairs(u.metadata)
    if applicable(xcorr_metadata, u, v, meta_val; kwargs...)
      m[meta_key] = xcorr_metadata(u, v, meta_val; kwargs...)
    else
      @warn "xcorr: not preserving signal metadata $meta_key"
    end
  end
  m
end

function DSP.xcorr(u::SignalStream{Tu, 1}, v::AbstractArray{Tv, Dv}; kwargs...) where {Tu, Tv, Dv}
  stream = DSP.xcorr(u.stream, v; kwargs...)
  # TODO: I really need to redesign Stream so that eltype is the final eltype
  # but I'll need to overhaul the iterator interface too. Probably should make a "chunks" iterator.
  T = eltype(eltype(stream))

  metadata=xcorr_metadata(u, v; kwargs...)

  stream_axis_name = u.stream_axis_name
  stream_axis_start = u.stream_axis_start
  stream_axis_step = u.stream_axis_step
  other_axes = Union{AbstractVector,Axis}[getaxis(v)[1:end-1]...]

  stream_axis_offset = Ref{Int}(u.stream_axis_offset[])
  stream_axis_offset[] += 1 - length(v)

  SignalStream{T,Dv}(;
    stream, metadata,
    stream_axis_name, stream_axis_start, stream_axis_step,
    other_axes,
    stream_axis_offset)
end
