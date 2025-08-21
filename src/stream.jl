
export Stream
export take_chunk!, try_take_chunk!, peek_chunks, peek_chunk
export take_frames!, try_take_frames!, peek_framess, peek_frames
export take_frame!, try_take_frame!, peek_frames, peek_frame
export tee

"""
Stream{T,N}

An abstract type representing an incremental source of N-dimensional data of element type T.
A Stream can be consumed in N-dimensional chunks which represent successive slices along
the N'th dimension.

The stream may be iterated over either directly (by element) or via the `chunks` iterator (by chunk).

Streams are inherently stateful, and it should be expected that iterating over the stream "consumes"
the stream. There is also support for looking ahead in the stream, using `peek` and other functions.

TODO: make things more thread-safe? Currently it's assumed that even if multiple threads are involved,
      as potentially in the case of AsyncStream, there must be only one producer and only one consumer.
TODO: a dedicated type for known-constant streams, which can be detected for optimizing certain algorithms

Required methods:
  TODO: take!, peek, chunks, etc
"""
abstract type Stream{T, N} end

# Intentionally not const
DEFAULT_CHUNK_SIZE :: Int = 1024

Base.IteratorSize(::Stream) = Base.SizeUnknown()
Base.eltype(::Stream{T}) where {T} = T
Base.ndims(::Stream{T,N}) where {T,N} = N

function Base.iterate(s::Stream)
  while true
    chunk = try_take_chunk!(s)
    if ismissing(chunk)
      return nothing
    end

    result = iterate(chunk)
    if !isnothing(result)
      item, state = result
      return item, (chunk, state)
    end
  end
end

function Base.iterate(s::Stream, state)
  chunk, state = state
  if !isnothing(state)
    result = iterate(chunk, state)
    if !isnothing(result)
      item, state = result
      return item, (chunk, state)
    end
  end

  iterate(s)
end

function tee(s::Stream{T, N}, n::Int=2; sz::Union{Int, AbstractVector{Int}}=1) where {T, N}
  # TODO: there may be a better way to handle this when s isa SyncStream
  channels = Array{Channel{AbstractArray{T, N}}}(undef, n)
  streams = Array{Stream{T,N}}(undef, n)
  for i in 1:n
    sz_i = (sz isa Int) ? sz : sz[i]
    channels[i] = Channel{AbstractArray{T, N}}(sz_i)
    streams[i] = AsyncStream{T, N}(channels[i])
  end

  worker = Task() do 
    while !isempty(streams)
      chunk = try_take_chunk!(s)
      if ismissing(chunk)
        break
      else
        to_delete = Int[]
        for (i, ch) in enumerate(channels)
          try
            put!(ch, chunk)
          catch
            push!(to_delete, i)
          end

          deleteat!(channels, to_delete)
        end
      end
    end

    for ch in channels
      close(ch)
    end
  end

  schedule(worker)

  streams
end

function zipWith(f::Function, s::Stream...)
  # TODO: better performance with async streams
  function generate(frames::Int, step::Int)
    xs = AbstractArray[]
    overlap = frames - step
    for stream in s
      chunk = try_take_frames!(stream, frames; overlap)

      if ismissing(chunk)
        return missing
      else
        push!(xs, chunk)
      end
    end
    shortest, longest = extrema(x -> size(x, ndims(x)), xs)

    if shortest == 0
      return missing
    end

    if longest != shortest
      for (i, chunk) in enumerate(xs)
        N = ndims(chunk)
        n = size(chunk, N)
        if n != shortest
          xs[i] = selectdim(chunk, N, 1:n)
        end
      end
    end

    function calc_frame(i::Int)
      args = []
      for x in xs
        if x isa AbstractVector
          push!(args, x[i])
        else
          push!(args, selectdim(x, N, i))
        end
      end
      f(args...)
    end

    frame1 = calc_frame(1)
    T = typeof(frame1)
    sz = (size(frame1)..., shortest)
    N = length(sz)
    result = Array{T}(undef, sz)
    selectdim(result, N, 1) .= frame1

    for i in 2:shortest
      selectdim(result, N, i) .= calc_frame(i)
    end

    result
  end

  frame_peek = generate(1, 0)

  T = eltype(frame_peek)
  N = ndims(frame_peek)
  SyncStream{T,N}(generate)
end

struct StreamChunksIterator{T,N}
  stream :: Stream{T,N}
end

function chunks(s::Stream{T,N}) where {T,N}
  StreamChunksIterator{T,N}(s)
end

Base.IteratorSize(::StreamChunksIterator) = Base.SizeUnknown()
Base.eltype(::StreamChunksIterator{T,N}) where {T,N} = AbstractArray{T,N}
Base.ndims(::StreamChunksIterator) = 1

function Base.iterate(s::StreamChunksIterator, state::Nothing=nothing)
  chunk = try_take_chunk!(s.stream)
  ismissing(chunk) ? nothing : (chunk, nothing)
end

struct StreamFramesIterator{T,N}
  stream :: Stream{T,N}
end

function frames(s::Stream{T,N}) where {T,N}
  StreamFramesIterator{T,N}(s)
end

Base.IteratorSize(::StreamFramesIterator) = Base.SizeUnknown()
Base.eltype(::StreamFramesIterator{T,N}) where {T,N} = AbstractArray{T,N-1}
Base.ndims(::StreamFramesIterator) = 1

function Base.iterate(s::StreamFramesIterator, state::Nothing=nothing)
  chunk = try_take_frame!(s.stream)
  ismissing(chunk) ? nothing : (chunk, nothing)
end
