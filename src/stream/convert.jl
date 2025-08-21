
function Base.convert(::Type{AsyncStream}, x::AbstractArray)
  T = eltype(x)
  N = ndims(x)
  AsyncStream{T,N}() do ch
    put!(ch, x)
  end
end

function Base.convert(::Type{SyncStream}, x::AbstractArray{T,N}) where {T,N}
  offset = 0; len = size(x, N)
  function generate(frames::Int, step::Int)
    frames = min(frames, len)
    chunk = selectdim(x, N, offset .+ (1:frames))

    offset += step; len = max(0, len - step)
    chunk
  end
  SyncStream{T,N}(generate)
end


function Base.convert(::Type{SyncStream}, s::AsyncStream{T, N}) where {T, N}
  function generate(frames::Int, step::Int)
    if step == 0
      peek_frames!(s, frames)
    elseif step == frames
      take_frames!(s, frames)
    else
      chunk = peek_frames!(s, frames)
      take_frames!(s, step)
      chunk
    end
  end
  SyncStream{T,N}(generate)
end

function Base.convert(::Type{AsyncStream}, s::SyncStream{T,N}) where {T,N}
  AsyncStream{T,N}() do ch
    while true
      chunk = try_take_chunk!(s)
      if ismissing(chunk)
        break
      else
        put!(ch, chunk)
      end
    end
  end
end

