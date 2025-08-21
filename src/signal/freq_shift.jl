
function freq_shift!(
    dest::AbstractArray{Tx,N},
    xs::AbstractArray{Tx,N};

    dim::Int=N,
    offset::Int=0,

    phase_start::Angle=0hc,
    phase_step::Angle,

    Tphase::Type{<:Real}=Float64) where {Tx <: Union{Complex, Quantity{<:Complex}}, N}

  phase_start_hc = Tphase(ustrip(hc, phase_start))
  phase_step_hc = Tphase(ustrip(hc, phase_step))

  if offset != 0
    phase_start_hc += offset * phase_step_hc
  end

  n = size(dest, dim)
  phase = StepRangeLen(phase_start_hc, phase_step_hc, n)

  #TODO: determine when it's appropriate to precalculate all the cispi values (probably when N > 1, but there might be a better cutoff based on the size of each slice)

  for (i, x) in pairs(IndexCartesian(), dest)
    j = i[dim]
    dest[i] *= cispi(phase[j])
  end

  dest
end

function freq_shift!(
    xs::AbstractArray{Tx,N};

    dim::Int=N,
    offset::Int=0,

    phase_start::Angle=0hc,
    phase_step::Angle,

    Tphase::Type{<:Real}=Float64) where {Tx <: Union{Complex,Quantity{<:Complex}}, N}
  freq_shift!(xs, xs; dim, offset, phase_start, phase_step, Tphase)
end

function freq_shift(
    xs::AbstractArray{Tx,N};

    dim::Int=N,
    offset::Int=0,

    phase_start::Angle=0hc,
    phase_step::Angle,

    Tphase::Type{<:Real}=Float64) where {Tx <: Union{Complex, Quantity{<:Complex}}, N}
  freq_shift!(similar(xs), xs; dim, offset, phase_start, phase_step, Tphase)
end

function freq_shift!(
    xs::AsyncStream{Tx, N};

    offset::Int=0,

    phase_start::Angle=0hc,
    phase_step::Angle,

    Tphase::Type{<:Real}=Float64) where {Tx <: Union{Complex, Quantity{<:Complex}}, N}

  AsyncStream{Tx,N}() do ch
    while true
      chunk = try_take_chunk!(xs)
      if ismissing(chunk)
        break
      else
        n = size(chunk, N)
        put!(ch, freq_shift!(chunk; dim=N, offset, phase_start, phase_step, Tphase))
        offset += n
      end
    end
  end
end

function freq_shift!(
    xs::SyncStream{Tx, N};

    offset::Int=0,

    phase_start::Angle=0hc,
    phase_step::Angle,

    Tphase::Type{<:Real}=Float64) where {Tx <: Union{Complex, Quantity{<:Complex}}, N}

  function generate(frames::Int, step::Int)
    chunk = xs.generate(frames, step)
    if ismissing(chunk)
      return chunk
    end

    result = freq_shift!(chunk; dim=N, offset, phase_start, phase_step, Tphase)
    offset += step
    result
  end

  SyncStream{Tx,N}(generate)
end

function freq_shift!(
    xs::SignalArray{Tx, N},
    freq_shift::Frequency,
    phase_shift::Angle=0hc;

    dim::Int=N,
    offset::Int=0,

    Tphase::Type{<:Real}=Float64) where {Tx <: Union{Complex, Quantity{<:Complex}}, N}

  phase_start = phase_shift
  phase_step = 2hc * ustrip(NoUnits, freq_shift * step(getaxis(xs, dim)))

  freq_shift!(parent(xs); dim, offset, phase_start, phase_step, Tphase)
end

function freq_shift!(
    xs::SignalStream{Tx, N},
    freq_shift::Frequency,
    phase_shift::Angle=0hc;

    offset::Int=0,

    Tphase::Type{<:Real}=Float64) where {Tx <: Union{Complex, Quantity{<:Complex}}, N}

  phase_start = phase_shift
  phase_step = 2hc * ustrip(NoUnits, freq_shift * xs.stream_axis_step)

  similar(freq_shift!(xs.stream; offset, phase_start, phase_step, Tphase), xs)
end
