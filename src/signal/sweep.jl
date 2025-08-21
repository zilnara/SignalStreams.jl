
# TODO: support phase noise
# TODO: support multi-dimensional signals
# TODO: support arbitrary phase polynomials
# TODO: support arbitrary phase steps with simple accumulation/numerical integration

function linear_sweep!(
    dest::AbstractArray{Tx,1};

    offset::Int=0,

    freq_step::Angle, # phase-shift per sample^2
    freq_start::Angle=0hc, # phase-shift per sample,
    phase_start::Angle=0hc,

    Tphase::Type{<:Real}=Float64) where {Tx <: Complex}

  phase_poly = Tphase[
    ustrip(hc, phase_start),
    ustrip(hc, freq_start),
    0.5 * ustrip(hc, freq_step),
   ]

  n = length(dest)
  for i in 1:n
    t = i+offset-1
    dest[i] = Tx(cispi(evalpoly(t, phase_poly)))
  end

  dest
end

function linear_sweep(
    n::Int;

    offset::Int=0,

    freq_step::Angle, # phase-shift per sample^2
    freq_start::Angle=0hc, # phase-shift per sample,
    phase_start::Angle=0hc,

    Tx::Type{<:Complex}=ComplexF64,
    Tphase::Type{<:Real}=Float64)
  linear_sweep!(Array{Tx}(undef, n); offset, freq_step, freq_start, phase_start, Tphase)
end

const SweepRate = Union{Quantity{T, Unitful.𝐓^-2, U}, Level{L, S, Quantity{T, Unitful.𝐓^-2, U}} where {L, S}} where {T, U}

function linear_sweep!(
    dest::AbstractArray{Tx, 1},
    fs::Frequency,
    sweep_rate::SweepRate=fs/s,
    freq_start::Frequency=0Hz;

    offset::Int=0,

    phase_start::Angle=0hc,

    Tphase::Type{<:Real}=Float64) where {Tx <: Complex}

  # convert frequency to phase-per-sample
  freq_start = ustrip(NoUnits, freq_start / fs) * cycle
  freq_step = ustrip(NoUnits, sweep_rate / fs^2) * cycle

  linear_sweep!(dest; offset, freq_start, freq_step, phase_start, Tphase)
end

function linear_sweep(
    n::Int,
    fs::Frequency,
    sweep_rate::SweepRate=fs/s,
    freq_start::Frequency=0Hz;

    offset::Int=0,

    time_start::Time=0s,
    phase_start::Angle=0hc,

    Tx::Type{<:Complex}=ComplexF64,
    Tphase::Type{<:Real}=Float64)
  time_step = invert_time_unit(inv(fs)) |> unit(time_start)
  if offset != 0
    time_start += offset * time_step
  end
  t = StepRangeLen(time_start, time_step, n)

  freq_step = sweep_rate / fs

  x = linear_sweep!(Array{Tx}(undef, n), fs, sweep_rate, freq_start; offset, phase_start, Tphase)

  SignalArray(x, Axis{:time}(t))
end

function linear_sweep(
    fs::Frequency,
    sweep_rate::SweepRate=fs/s,
    freq_start::Frequency=0Hz;

    time_start::Time=0s,
    phase_start::Angle=0hc,

    Tx::Type{<:Complex}=ComplexF64,
    Tphase::Type{<:Real}=Float64)
  offset::Int = 0
  function generate(frames::Int, step::Int)
    chunk = Array{Tx}(undef, frames)
    linear_sweep!(chunk, fs, sweep_rate, freq_start; offset, phase_start, Tphase)
    offset += step
    chunk
  end

  time_step = invert_time_unit(inv(fs)) |> unit(time_start)
  SignalStream{Tx,1}(generate; stream_axis_name=:time, stream_axis_start=time_start, stream_axis_step=time_step)
end

