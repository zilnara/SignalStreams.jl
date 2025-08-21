
export SignalStream
export zipWith

struct SignalStream{T,N}
  stream              :: Stream{T,N}
  metadata            :: Dict{Symbol, SignalMeta}
  stream_axis_name    :: Union{Missing, Symbol}
  stream_axis_start   :: Number
  stream_axis_step    :: Number
  other_axes          :: AbstractVector{Union{AbstractVector, Axis}}

  stream_axis_offset  :: Ref{Int}

  function SignalStream{T, N}(;
    stream              :: Stream{T,N},
    metadata            :: Dict{Symbol, SignalMeta} = Dict{Symbol, SignalMeta}(),
    stream_axis_name    :: Union{Missing, Symbol}   = missing,
    stream_axis_start   :: Number                   = 1,
    stream_axis_step    :: Number                   = 1,
    other_axes          :: AbstractVector{Union{AbstractVector, Axis}} = [],
    stream_axis_offset  :: Ref{Int}                 = Ref(0)
  ) where {T, N}

    ax_dims = 1 + length(other_axes)
    @assert ax_dims == N "SignalStream axis dimensions do not match data dimensions ($ax_dims vs $N)"
    # TODO: check that stream_axis_start and stream_axis_step are dimensionally compatible

    new{T, N}(stream, metadata, stream_axis_name, stream_axis_start, stream_axis_step, other_axes, stream_axis_offset)
  end
end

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
    stream_axis_offset = Ref(s.stream_axis_offset[]),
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
    stream_axis_offset = Ref(s.stream_axis_offset[]),
    kwargs...
  )
end

function peek_axes!(s::SignalStream{T, N}, n::Int; stream_axis_offset::Int=s.stream_axis_offset[]) where {T, N}
  stream_axis_start = s.stream_axis_start + stream_axis_offset * s.stream_axis_step
  stream_axis = StepRangeLen(stream_axis_start, s.stream_axis_step, n)

  if !ismissing(s.stream_axis_name)
    stream_axis = Axis{s.stream_axis_name}(stream_axis)
  end

  Union{AbstractVector, Axis}[s.other_axes..., stream_axis]
end

function take_axes!(s::SignalStream{T, N}, n::Int) where {T, N}
  ax = peek_axes!(s, n)
  s.stream_axis_offset[] += n
  ax
end

function peek_chunk(s::SignalStream{T, N}) where {T, N}
  chunk = peek_chunk(s.stream)
  if ismissing(chunk)
    return missing
  end

  axes = peek_axes!(s, size(chunk, N))
  SignalArray(chunk, axes...; s.metadata...)
end

function peek_chunks(s::SignalStream{T, N}, n::Int) where {T, N}
  stream_chunks = peek_chunks(s.stream, n)
  stream_axis_offset = s.stream_axis_offset[]

  signal_chunks = Array{SignalArray{T, N}}(undef, length(stream_chunks))
  for (i, chunk) in enumerate(stream_chunks)
    axes = peek_axes!(s, size(chunk, N); stream_axis_offset)
    stream_axis_offset += length(chunk)

    signal_chunks[i] = SignalArray(chunk, axes...; s.metadata...)
  end

  signal_chunks
end

function try_take_chunk!(s::SignalStream{T, N}) where {T, N}
  chunk = try_take_chunk!(s.stream)
  if ismissing(chunk)
    return missing
  end

  axes = take_axes!(s, size(chunk, N))
  SignalArray(chunk, axes...; s.metadata...)
end

function try_take_frame!(s::SignalStream{T,N}) where {T,N}
  frame = try_take_frame!(s.stream)
  if ismissing(frame)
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

  xs, m = try_take_frames!(s.stream, n; flatten, overlap, return_length=true, kwargs...)

  if m == 0
    return missing
  elseif flatten
    axes = take_axes!(s, size(xs, N))
    xs = SignalArray(xs, axes...; s.metadata...)
  else
    chunks = SignalArray{T,N}[]
    for x in xs
      axes = take_axes!(s, size(x, N))
      push!(chunks, SignalArray(x, axes...; s.metadata...))
    end
    xs = chunks
  end

  s.stream_axis_offset[] -= clamp(overlap, 0, m)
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

