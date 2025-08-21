
# TODO: map_chunks, map_frames, etc
# TODO: enumerate, enumerate_chunks, enumerate_frames, etc

function Base.map(f, s::SyncStream{T,N}) where {T,N}
  chunk = s.generate(1,0)
  U = ismissing(chunk) ? T : eltype(chunk)
  function generate(frames::Int, step::Int)
    chunk = s.generate(frames, step)
    ismissing(chunk) ? chunk : map(f, chunk)
  end
  SyncStream{U,N}(generate)
end

function Base.map(f, s::AsyncStream{T,N}) where {T,N}
  first_chunk = try_take_chunk!(s)

  if ismissing(first_chunk)
    U = T
  else
    first_chunk = map(f, first_chunk)
    U = eltype(first_chunk)
  end

  AsyncStream{U,N}() do ch
    if !ismissing(first_chunk)
      put!(ch, first_chunk)
    end

    while true
      chunk = try_take_chunk!(s)
      if ismissing(chunk)
        break
      else
        put!(ch, map(f, chunk))
      end
    end
  end
end

