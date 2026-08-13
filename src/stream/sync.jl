
export SyncStream

struct SyncStream{T, N} <: Stream{T,N}
  # Someday this might get more complex but for now, favor simplicity.
  # "generate" function will be called with a size argument and a step argument.
  # Size is the number of output "frames" to generate, and step is the number to advance.
  # standard "take" operation sets these equal, while standard "peek" operation sets advance to 0.
  # It is allowed to return less than the requested number of frames if and only if the stream is at its end.
  generate    :: Function
end

function _generate(
    s::SyncStream{T,N},
    frames::Int,
    step::Int;

    incomplete::Symbol=:keep,
    return_length::Bool=false) where {T, N}
  step_orig = step
  if incomplete == :put_back
    step = 0
  end
  chunk = s.generate(frames, step)
  if ismissing(chunk)
    return return_length ? (chunk, 0) : chunk
  end

  m = size(chunk, N)
  if m == 0
    chunk = missing
    return return_length ? (chunk, 0) : chunk
  elseif m == frames
    if incomplete == :put_back
      s.generate(0, step_orig)
    end

    return return_length ? (chunk, m) : chunk
  elseif m < frames
    if incomplete == :keep
      return return_length ? (chunk, m) : chunk
    elseif incomplete == :zero_pad
      padded_size = collect(size(chunk))
      padded_size[N] = frames
      padded = similar(chunk, Tuple(padded_size))
      selectdim(padded, N, 1:m) .= chunk
      selectdim(padded, N, m+1:frames) .= zero(T)
      return return_length ? (padded, frames) : padded
    elseif (incomplete == :discard) || (incomplete == :put_back)
      chunk = missing
      return return_length ? (chunk, m) : chunk
    else
      throw(ArgumentError("Unknown incomplete-result policy ($incomplete)"))
    end
  else
    throw(ErrorException("generated chunk size is invalid"))
  end
end

function try_take_frames!(
    s::SyncStream{T,N},
    frames::Int;

    flatten::Bool=true,
    overlap::Int=0,
    incomplete::Symbol=:keep,
    return_length::Bool=false) where {T,N}
  step = max(0, frames-overlap)
  xs = _generate(s, frames, step; incomplete, return_length)

  if flatten
    return xs
  else
    if return_length
      xs, n = xs
      return (Vector{T}[xs], n)
    else
      return Vector{T}[xs]
    end
  end
end

function peek_frames(s::SyncStream{T,N}, n::Int; incomplete::Symbol=:keep) where {T, N}
  _generate(s, n, 0; incomplete)
end

function try_take_frame!(s::SyncStream{T,N}; incomplete::Symbol=:keep) where {T, N}
  frame = try_take_frames!(s, 1; incomplete)
  if ismissing(frame)
    frame
  else
    dropdims(frame; dims=N)
  end
end

function peek_frame(s::SyncStream{T, N}; incomplete::Symbol=:keep) where {T, N}
  frame = peek_frames(s, 1; incomplete)
  if ismissing(frame)
    frame
  else
    dropdims(frame; dims=N)
  end
end

function take_frames!(s::SyncStream{T, N}, n::Int; incomplete::Symbol=:keep) where {T, N}
  chunk = try_take_frames!(s, n; incomplete)
  if ismissing(chunk)
    throw(ErrorException("End of stream"))
  end
  chunk
end

function take_frame!(s::SyncStream{T, N}; incomplete::Symbol=:keep) where {T, N}
  chunk = try_take_frame!(s; incomplete)
  if ismissing(chunk)
    throw(ErrorException("End of stream"))
  end
  chunk
end

function peek_chunk(s::SyncStream{T,N}, frames::Int=DEFAULT_CHUNK_SIZE) where {T,N}
  peek_frames(s, frames)
end

function take_chunk!(s::SyncStream{T, N}, frames::Int=DEFAULT_CHUNK_SIZE) where {T,N}
  take_frames!(s, frames)
end

function try_take_chunk!(s::SyncStream{T, N}, frames::Int=DEFAULT_CHUNK_SIZE) where {T,N}
  try_take_frames!(s, frames)
end

