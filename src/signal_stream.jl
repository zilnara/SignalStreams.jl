
export SignalStream
export zipWith

struct SignalStream{T,N}
  stream              :: Stream{T,N}
  metadata            :: Dict{Symbol, SignalMeta}
  stream_axis_name    :: Union{Missing, Nothing, Symbol}
  stream_axis_start   :: Number
  stream_axis_step    :: Number
  other_axes          :: AbstractVector{Union{AbstractVector, Axis}}

  # if stream_axis_offset is missing, stream must yield SignalArray chunks.
  # the other axis-related parameters should still be filled in correctly,
  # if possible, since other code may inspect them for information about
  # the stream. (TODO: can we make other code not do that?)
  stream_axis_offset  :: Union{Nothing, Ref{Int}}

  function SignalStream{T, N}(;
    stream              :: Stream{T,N},
    metadata            :: Dict{Symbol, SignalMeta} = Dict{Symbol, SignalMeta}(),
    stream_axis_name    :: Union{Missing, Symbol}   = missing,
    stream_axis_start   :: Number                   = 1,
    stream_axis_step    :: Number                   = 1,
    other_axes          :: AbstractVector{Union{AbstractVector, Axis}} = AbstractVector[],
    stream_axis_offset  :: Union{Nothing, Ref{Int}} = Ref(0)
  ) where {T, N}

    ax_dims = 1 + length(other_axes)
    @assert ax_dims == N "SignalStream axis dimensions do not match data dimensions ($ax_dims vs $N)"
    # TODO: check that stream_axis_start and stream_axis_step are dimensionally compatible

    new{T, N}(stream, metadata, stream_axis_name, stream_axis_start, stream_axis_step, other_axes, stream_axis_offset)
  end
end

Base.eltype(::SignalStream{T}) where T = T
Base.ndims(::SignalStream{T,N}) where {T,N} = N

function SignalStream{T,N}(func::Function, args...; channel=Dict(), kwargs...) where {T,N}
  if isempty(args) && isempty(channel) && hasmethod(func, Tuple{Int,Int})
    stream = SyncStream{T,N}(func)
  else
    stream = AsyncStream{T, N}(func, args...; channel...)
  end

  SignalStream{T,N}(; stream, kwargs...)
end

function Base.similar(stream::Stream{T,N}, s::SignalStream{T, N}; kwargs...) where {T, N}
  SignalStream{T, N}(;
    stream,
    metadata = copy(s.metadata),
    stream_axis_name = s.stream_axis_name,
    stream_axis_start = s.stream_axis_start,
    stream_axis_step = s.stream_axis_step,
    other_axes = copy(s.other_axes),
    stream_axis_offset = isnothing(s.stream_axis_offset) ? nothing : Ref(s.stream_axis_offset[]),
    kwargs...
  )
end

function Base.similar(func::Function, s::SignalStream{T, N}; kwargs...) where {T, N}
  SignalStream{T, N}(func;
    metadata = copy(s.metadata),
    stream_axis_name = s.stream_axis_name,
    stream_axis_start = s.stream_axis_start,
    stream_axis_step = s.stream_axis_step,
    other_axes = copy(s.other_axes),
    stream_axis_offset = isnothing(s.stream_axis_offset) ? nothing : Ref(s.stream_axis_offset[]),
    kwargs...
  )
end

function _interpret_axes( s::SignalStream, n::Int, offset::Int)
  stream_axis_start = s.stream_axis_start + offset * s.stream_axis_step
  stream_axis = StepRangeLen(stream_axis_start, s.stream_axis_step, n)

  if !ismissing(s.stream_axis_name)
    stream_axis = Axis{s.stream_axis_name}(stream_axis)
  end

  Union{AbstractVector, Axis}[s.other_axes..., stream_axis]
end

"""
Take the thing yielded by the inner stream of a SignalStream{T,N} and interpret it as a
SignalArray{T,N} based on the state of the stream.

This involves adding metadata and axes as needed, and potentially also advancing the
stream's internal offset for generating the "stream axis"
"""
function _interpret_chunk end

function _interpret_chunk(chunk::Missing, _...)
  chunk
end

function _interpret_chunk(chunk::SignalArray{T, N}, s::SignalStream{T, N}, _offset::Any) where {T, N}
  chunk
end

function _interpret_chunk(chunk::MetaArray, s::SignalStream, offset::Any)
  _interpret_abstract_chunk(parent(chunk), s, offset; metadata=getmeta(chunk))
end

function _interpret_chunk(chunk::AbstractArray{T, N}, s::SignalStream{T, N}, offset::Any) where {T, N}
  _interpret_abstract_chunk(chunk, s, offset)
end

function _interpret_abstract_chunk(chunk::AbstractArray{T, N}, s::SignalStream{T, N}, offset::Nothing; _...) where {T, N}
  error("This stream has no offset information, it must therefore natively return SignalArray chunks")
end

function _interpret_abstract_chunk(chunk::AbstractArray{T, N}, s::SignalStream{T, N}, offset::Int; metadata=s.metadata) where {T, N}
  axes = _interpret_axes(s, size(chunk, N), offset)
  SignalArray(chunk, axes...; metadata...)
end

function _interpret_abstract_chunk(chunk::AbstractArray{T, N}, s::SignalStream{T, N}, offset::Ref{Int}; metadata=s.metadata) where {T, N}
  n = size(chunk, N)
  axes = _interpret_axes(s, n, offset[])
  offset[] += n
  SignalArray(chunk, axes...; metadata...)
end

function peek_chunk(s::SignalStream{T, N}) where {T, N}
  offset = isnothing(s.stream_axis_offset) ? nothing : s.stream_axis_offset[]
  chunk = peek_chunk(s.stream)
  _interpret_chunk(chunk, s, offset)
end

function peek_chunks(s::SignalStream{T, N}, n::Int) where {T, N}
  offset = isnothing(s.stream_axis_offset) ? nothing : Ref(s.stream_axis_offset[])
  stream_chunks = peek_chunks(s.stream, n)

  signal_chunks = Array{SignalArray{T, N}}(undef, length(stream_chunks))
  for (i, chunk) in enumerate(stream_chunks)
    signal_chunks[i] =  _interpret_chunk(chunk, s, offset)
  end

  signal_chunks
end

function try_take_chunk!(s::SignalStream{T, N}) where {T, N}
  chunk = try_take_chunk!(s.stream)
  _interpret_chunk(chunk, s, s.stream_axis_offset)
end

function try_take_frame!(s::SignalStream{T,N}) where {T,N}
  frame = try_take_frame!(s.stream)
  if ismissing(frame)
    frame
  elseif frame isa SignalArray{T,N-1}
    frame
  else
    SignalArray(x, s.other_axes...; s.metadata...)
  end
end

function try_take_frames!(
  s::SignalStream{T, N},
  n::Int;

  flatten::Bool=true,
  overlap::Int=0,
  return_length::Bool=false,
  kwargs...
) where {T, N}

  # TODO don't coalesce stream across gaps in the stream axis (probably handled in s.stream somehow?
  xs, m = try_take_frames!(s.stream, n; flatten, overlap, return_length=true, kwargs...)

  if m == 0
    return missing
  elseif flatten
    xs = _interpret_chunk(xs, s, s.stream_axis_offset)
  else
    chunks = SignalArray{T,N}[]
    for x in xs
      x = _interpret_chunk(x, s, s.stream_axis_offset)
      push!(chunks, x)
    end
    xs = chunks
  end

  if !isnothing(s.stream_axis_offset)
    s.stream_axis_offset[] -= clamp(overlap, 0, m)
  end

  return return_length ? (xs, m) : xs
end

function try_take_frames!(s::SignalStream, q::Quantity, args...; kwargs...)
  n = ustrip(NoUnits, q / s.stream_axis_step)
  n = round(Int, n)
  try_take_frames!(s, n, args...; kwargs...)
end

function zipWith(
    f::Function,
    s::SignalStream...;

    metadata::Dict{Symbol,SignalMeta}=Dict{Symbol,SignalMeta}(),
    other_axes::AbstractVector{Union{AbstractVector,Axis}}=Union{AbstractVector,Axis}[])
  @assert !isempty(s)
  @assert !isnothing(stream_axis_offset) "TODO: handle potentially discontinuous streams"

  stream_axis_name = s[1].stream_axis_name
  stream_axis_start = s[1].stream_axis_start
  stream_axis_step = s[1].stream_axis_step
  stream_axis_offset = Ref{Int}(s[1].stream_axis_offset[])
  streams = Array{Stream}(undef, length(s))
  for i in 1:length(s)
    if ismissing(stream_axis_name)
      stream_axis_name = s[i].stream_axis_name
    elseif !ismissing(s[i].stream_axis_name)
      @assert s[i].stream_axis_name == stream_axis_name
    end
    @assert s[i].stream_axis_step == stream_axis_step
    # TODO: Allow start/offset mismatch if combined result is the same?
    @assert s[i].stream_axis_start == stream_axis_start
    @assert s[i].stream_axis_offset[] == stream_axis_offset[]
    streams[i] = s[i].stream
  end

  SignalStream(;
    stream = zipWith(f, streams...),
    metadata,
    stream_axis_name, stream_axis_start, stream_axis_step, stream_axis_offset,
    other_axes)
end

