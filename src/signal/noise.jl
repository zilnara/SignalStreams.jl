
function awgn(n::Integer, sigma::Real=1; Tx::Type=ComplexF64)
  Tr = real(Tx)
  if Tx == Tr
    sigma = Tr(sigma)
    dist = Normal(zero(Tr), sigma)
    rand(dist, n)
  else
    sigma = Tr(sigma * sqrt(0.5))
    dist = Normal(zero(Tr), sigma)
    Tx.(rand(dist, n), rand(dist, n))
  end
end

function awgn(n::Integer, p::Power, z0::Impedance=50Ω; Tx=ComplexF64)
  sigma = si_scale(sqrt(p * z0) |> V)
  sigma, u = ustrip(sigma), unit(sigma)
  awgn(n, sigma; Tx) * u
end

function awgn(duration::Union{Int, Time}, fs::Frequency, sigma::Real=1.0; t0::Time=0s, Tx::Type=ComplexF64)
  n = duration
  if n isa Time
    n = floor(Int, duration * fs)
  end

  dt = invert_time_unit(inv(fs))
  ax = StepRangeLen(t0, dt, n)
  SignalArray(awgn(n, sigma; Tx), ax)
end

function awgn(duration::Union{Int, Time}, fs::Frequency, p::Power, z0::Impedance=50Ω; t0::Time=0s, Tx::Type=ComplexF64)
  n = duration
  if n isa Time
    n = floor(Int, duration * fs)
  end

  dt = invert_time_unit(inv(fs))
  ax = StepRangeLen(t0, dt, n)
  SignalArray(awgn(n, p, z0; Tx), ax; z0)
end

function awgn(fs::Frequency, sigma::AbstractFloat=1.0; t0::Time=0s, Tx=ComplexF64, chunk_size::Int=DEFAULT_CHUNK_SIZE)
  dt = invert_time_unit(inv(fs))
  SignalStream{Tx, 1}(stream_axis_name=:time, stream_axis_start=t0, stream_axis_step=dt) do ch
    while true
     put!(ch, awgn(chunk_size, sigma; Tx))
    end
  end
end

function awgn(fs::Frequency, p::Power, z0::Impedance=50Ω; t0::Time=0s, Tx=ComplexF64, chunk_size::Int=DEFAULT_CHUNK_SIZE)
  dt = invert_time_unit(inv(fs))

  sigma = si_scale(sqrt(p * z0) |> V)
  sigma, u = ustrip(sigma), unit(sigma)
  T = typeof(zero(Tx) * u)

  stream_axis_start = t0
  stream_axis_step = dt

  # TODO: more user-friendly way to init this
  metadata = Dict{Symbol, SignalMeta}(:z0 => CharacteristicImpedance(z0))

  SignalStream{T, 1}(;stream_axis_name=:time, stream_axis_start, stream_axis_step, metadata) do ch
    while true
      put!(ch, awgn(chunk_size, sigma; Tx) * u)
    end
  end
end

