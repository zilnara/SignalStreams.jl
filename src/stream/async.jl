
export AsyncStream

struct AsyncStream{T, N} <: Stream{T,N}
  source     :: Channel{AbstractArray{T,N}}
  lookahead  :: Vector{AbstractArray{T,N}}

  function AsyncStream{T,N}(source::Channel{AbstractArray{T,N}}) where {T,N}
    new(source, AbstractArray{T,N}[])
  end
end

function AsyncStream{T,N}(func::Function, args...; kwargs...) where {T, N}
  AsyncStream{T,N}(Channel{AbstractArray{T,N}}(func, args...; kwargs...))
end

function try_take!(c::Channel)
  try
    return take!(c)
  catch e
    if e isa InvalidStateException && e.state == :closed
      return missing
    else
      rethrow(e)
    end
  end
end

function take_chunk!(s::AsyncStream)
  if isempty(s.lookahead)
    take!(s.source)
  else
    popfirst!(s.lookahead)
  end
end

function try_take_chunk!(s::AsyncStream)
  if isempty(s.lookahead)
    try_take!(s.source)
  else
    popfirst!(s.lookahead)
  end
end

function peek_chunks(s::AsyncStream, n::Int)
  while length(s.lookahead) < n
    chunk = try_take!(s.source)
    if chunk === missing
      n = length(s.lookahead)
      break
    else
      push!(s.lookahead, chunk)
    end
  end

  s.lookahead[1:n]
end

function peek_chunk(s::AsyncStream)
  cs = peek_chunks(s, 1)
  isempty(cs) ? missing : cs[1]
end

function try_take_frames!(
    s::AsyncStream{T,N},
    frames::Int;

    flatten::Bool=true,
    overlap::Int=0,
    incomplete::Symbol=:keep,
    return_length::Bool=false) where {T,N}

  x = try_take_chunk!(s)
  if ismissing(x)
    if return_length
      return missing, 0
    else
      return missing
    end
  end

  m = size(x, N)
  if m >= frames
    if m > frames || overlap > 0
      pushfirst!(s.lookahead, selectdim(x, N, frames+1-overlap:m))
    end
    x = selectdim(x, N, 1:frames)
    xs = flatten ? x : AbstractArray{T,N}[x]
    total_len = frames
  elseif flatten
    pushfirst!(s.lookahead, x)
    out_size = collect(size(x))
    out_size[N] = frames
    return try_take_frames!(s, similar(x, Tuple(out_size)); overlap, incomplete, return_length)
  else
    xs = AbstractArray{T,N}[x]
    remaining = frames - m

    total_len = m

    while remaining > 0
      x = try_take_chunk!(s)
      if ismissing(x)
        if incomplete == :keep
          # no-op
        elseif incomplete == :zero_pad
          padding_size = collect(size(xs[1]))
          padding_size[N] = frames - total_len
          push!(xs, zeros(T, Tuple(padding_size)))
        elseif incomplete == :put_back
          pushfirst!(s.lookahead, xs...)
          empty!(xs)
        end

        overlap = 0
        break
      end

      m = size(x, N)
      total_len += m

      if m > remaining
        push!(xs, selectdim(x, N, 1:remaining))
        pushfirst!(s.lookahead, selectdim(x, N, remaining+1:m))
        total_len = frames
        remaining = 0
      else
        push!(xs, x)
        remaining -= m
      end
    end

    j = length(xs)
    while overlap > 0 && j > 0
      x = xs[j]; j -= 1
      l = size(x, N)

      if l <= overlap
        pushfirst!(s.lookahead, x)
        overlap -= l
      else
        pushfirst!(s.lookahead, selectdim(x, N, l+1-overlap:l))
        overlap = 0
      end
    end
  end

  if return_length
    return xs, total_len
  else
    return xs
  end
end

function try_take_frames!(
    s::AsyncStream{T,N},
    xs::Array{T, N},
    offset::Int=0,
    count::Int=size(xs,N)-offset;

    overlap::Int=0,
    incomplete::Symbol=:keep,
    return_length::Bool=false) where {T,N}
  taken = AbstractArray{T,N}[]
  orig_offset = offset
  overlap_start = 1 + offset + count - overlap

  while count > 0
    x = try_take_chunk!(s)
    if ismissing(x)
      if offset == 0
        xs = missing
        overlap = 0
      elseif incomplete == :keep
        xs = selectdim(xs, N, 1:offset)
      elseif incomplete == :put_back
        pushfirst!(s.lookahead, taken...)
        offset = orig_offset
        overlap = 0
      end

      break
    end

    if incomplete == :put_back
      push!(taken, x)
    end

    m = size(x, N)
    if m <= count
      selectdim(xs, N, offset .+ (1:m)) .= x
      offset += m
      count -= m
    else
      selectdim(xs, N, offset .+ (1:count)) .= selectdim(x, N, 1:count)
      pushfirst!(s.lookahead, selectdim(x, N, count+1:m))
      offset += count
      count = 0
    end
  end

  if overlap_start <= offset
    pushfirst!(s.lookahead, selectdim(xs, N, overlap_start:offset))
  end

  if return_length
    return xs, offset - orig_offset
  else
    return xs
  end
end

function take_frames!(
    s::AsyncStream{T,N},
    frames::Int;

    flatten::Bool=true,
    overlap::Int=0,
    incomplete::Symbol=:keep,
    return_length::Bool=false) where {T,N}

  chunk = try_take_frames!(s, frames; flatten, overlap, incomplete, return_length)
  if ismissing(chunk)
    throw(ErrorException("End of stream"))
  end
  chunk
end

function take_frames!(
    s::AsyncStream{T,N},
    xs::Array{T, N},
    offset::Int=0,
    count::Int=size(xs,N)-offset;

    overlap::Int=0,
    incomplete::Symbol=:keep,
    return_length::Bool=false) where {T,N}

  chunk = try_take_frames!(s, xs; overlap, incomplete, return_length)
  if ismissing(chunk)
    throw(ErrorException("End of stream"))
  end
  chunk
end

function peek_frames(
    s::AsyncStream{T,N},
    frames::Int;

    flatten::Bool=true,
    incomplete::Symbol=:keep,
    return_length::Bool=false) where {T,N}

  try_take_frames!(s, frames; overlap=frames, flatten, incomplete, return_length)
end

function peek_frames(
    s::AsyncStream{T,N},
    xs::Array{T, N},
    offset::Int=0,
    count::Int=size(xs,N)-offset;

    incomplete::Symbol=:keep,
    return_length::Bool=false) where {T,N}

  try_take_frames!(s, xs, offset, count; overlap=count, incomplete, return_length)
end

function peek_frame(s::AsyncStream{T, N}; incomplete::Symbol=:keep) where {T, N}
  frame = peek_frames(s, 1; incomplete)
  if ismissing(frame)
    frame
  else
    dropdims(frame; dims=N)
  end
end

function try_take_frame!(s::AsyncStream{T,N}; incomplete::Symbol=:keep) where {T, N}
  frame = try_take_frames!(s, 1; incomplete)
  if ismissing(frame)
    frame
  else
    dropdims(frame; dims=N)
  end
end

function take_frame!(s::AsyncStream{T, N}; incomplete::Symbol=:keep) where {T, N}
  chunk = try_take_frame!(s; incomplete)
  if ismissing(chunk)
    throw(ErrorException("End of stream"))
  end
  chunk
end
