struct Resample <: ChannelImpairment
  rate :: Real

  bw :: Real
  taps_per_phase :: Int
  num_phases :: Int
  farrow_order :: Int
end

function Resample(
  rate :: Real; 

  bw :: Real = 1,
  taps_per_phase :: Integer = 24,
  num_phases :: Integer = 32,
  farrow_order :: Integer = 7,
)
  Resample(rate, bw, taps_per_phase, num_phases, farrow_order)
end

impair(x::AbstractArray, y::Resample) = resample(x, y.rate; bw=y.bw, taps_per_phase=y.taps_per_phase, num_phases=y.num_phases, farrow_order=y.farrow_order)

impair!(x::AbstractArray, y::Resample) = impair(x, y)
impair!(x::SignalStream, y::Resample) = resample!(x, y.rate; bw=y.bw, taps_per_phase=y.taps_per_phase, num_phases=y.num_phases, farrow_order=y.farrow_order)

