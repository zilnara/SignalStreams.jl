
# Simple time-shift impairment.
# TODO: support time-varying delays, etc

struct TimeShift <: ChannelImpairment
  delay :: Union{Real,Quantity{<:Real}}
  max_order :: Int
end

TimeShift(delay::Union{Real, Quantity{<:Real}}; max_order::Int=7) = TimeShift(delay, max_order)

function _calc_delay(x::SignalStream, t::TimeShift)
  delay = t.delay
  if delay isa Quantity
    (delay / x.stream_axis_step) |> NoUnits
  else
   delay
  end
end

function impair!(x::SignalStream{T, N}, t::TimeShift) where {T, N}
  # TODO: transform metadata if needed?
  # TODO: this could be a synchronous stream, especially if the transformed stream is
  similar(x) do ch
    delay = _calc_delay(x, t)

    if isinteger(delay)
      order = missing
      fdfcoef = missing
      startup_delay = delay
    else
      order = FractionalDelayFilter.filtord(delay, maxorder=t.max_order)
      (fdfcoef, startup_delay) = FractionalDelayFilter.getfdfcoef(order, delay)

      # For some reason, getfdfcoef is really bad at normalization
      fdfcoef ./= sum(fdfcoef)

      # consume first output. not 100% sure why, but that's what FractionalDelayFilter.fdfilter does, and it works out. I suspect it's just an edge case of the way getfdfcoef works.
      if startup_delay > 0
        startup_delay -= 1
        eat_first = false
      else
        eat_first = true
      end
    end

    if startup_delay > 0
      chunk = peek_chunk(x.stream)

      sz = collect(size(chunk))
      sz[N] = startup_delay
      chunk = similar(chunk, Tuple{Int}(sz...))
      fill!(chunk, zero(T))

      put!(ch, chunk)
    end

    if ismissing(fdfcoef)
      while true
        put!(ch, take_chunk!(x.stream))
      end
    else
      @warn "TODO: handle multi-dimensional signals"
      fdf = FIRFilter(fdfcoef)
      while true
        chunk = filt(fdf, take_chunk!(x.stream))
        if isempty(chunk)
          continue
        end

        if eat_first
          chunk = @view chunk[2:end]
          eat_first = false
        end

        put!(ch, chunk)
      end
    end
  end
end

function repair!(x::SignalStream{T, N}, t::TimeShift) where {T, N}
  delay = _calc_delay(x, t)
  idelay, fdelay = divrem(delay, 1)
  idelay = round(Int, idelay)
  if fdelay != 0
    # Align to integer delay
    fshift = (1 + t.max_order) ÷ 2
    fshift = max(1, fshift)

    x = impair!(x, TimeShift(fshift - fdelay, t.max_order))
    idelay += fshift
  end

  # skip delay samples, but in an "illegal" way that doesn't track them on the stream axis
  try_take_frames!(x.stream, idelay)
  x
end

