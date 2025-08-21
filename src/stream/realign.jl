# TODO: support signals of arbitrary dimension 
# TODO: probably deprecate this now that the stream API offers more direct control over chunk sizes anyway
export realign_chunks
function realign_chunks(
  src::AsyncStream{T,N},
  alignment::Int;

  last::Symbol=:keep
) where {T,N}

  AsyncStream{T,N}() do ch
    while true
      lookahead = peek_chunk(src)
      if ismissing(lookahead)
        break
      end

      n = size(lookahead, N)
      if n < alignment
        chunk, m = take_frames!(src, alignment; incomplete=last, return_length=true)
      else
        chunk, m = take_frames!(src, (n ÷ alignment) * alignment; incomplete=last, return_length=true)
      end

      if m > 0
        put!(ch, chunk)
      else
        break
      end
    end
  end
end

function realign_chunks(
    src::SyncStream{T,N},
    alignment::Int,
    min_frames::Int=DEFAULT_CHUNK_SIZE;

    last::Symbol=:keep
  ) where {T, N}
  request_frames = alignment * div(min_frames, alignment, RoundUp)

  AsyncStream{T, N}() do ch
    while true
      chunk = try_take_frames!(src, request_frames; incomplete=last)
      # TODO: handle ending better; truncate at next multiple of alignment if longer

      if ismissing(chunk)
        break
      else
        put!(ch, chunk)
      end
    end
  end
end
