using Distributions

abstract type MultipathFading end
function multipath_fading_filter end

# TODO: time-varying multipath

"""
A multipath "discrete tapped delay line" (DTDL) fading model, empirically determined in
Ref. [Yu:2017](@cite), available at <https://doi.org/10.1049/iet-com.2015.1004>.

The model has been parameterized slightly differently, to separate the handling of path
loss, sampling rate, and overall delay spread.

It is likely no longer valid to the specific physical environment of the experiment
performed in the paper, for multiple reasons. But it gives results that are qualitatively
plausible, and we can replace it with a better model if needed.

# References

* [Yu:2017](@cite) Yu, Y., Liu, Y., Lu, W.J., Jin, S., Zhu, H.B.: Modeling and simulation
  of channel power delay profile under indoor stair environment. IET Commun.
  11(1), 119–126 (2017)
"""
@kwdef struct NakagamiFadingModel <: MultipathFading
  # Parameters related to direct path
  k_1 :: Number
  c_1 :: Number
  m_1 :: Number
  σ_1 :: Number
  z_1 :: Distribution = Normal(m_1, σ_1)

  # Parameters related to decay rate for indirect paths
  k_2 :: Number
  c_2 :: Number
  m_2 :: Number
  σ_2 :: Number
  z_2 :: Distribution = Normal(m_2, σ_2)

  # distribution of normalized amplitudes
  m_3 :: Number
  σ_3 :: Number
  k_0 :: Number
  μ   :: Distribution = truncated(LogNormal(m_3, σ_3), lower=0.5)
end

# TODO: document. Also, recommended range is ~2-10m
const STAIRWELL_FADING_MODEL = NakagamiFadingModel(
  k_1=-0.05, c_1=+0.68, m_1=+0.00, σ_1=+0.09,
  k_2=-0.01, c_2=+0.13, m_2=+0.00, σ_2=+0.01,
  m_3=+0.15, σ_3=+0.24, k_0=+1.16)

function multipath_fading_filter(
  mp::NakagamiFadingModel,
  distance::Length,
  fs::Frequency,
  N::Int;

  T::Type=ComplexF64,
  rng::Random.AbstractRNG=Random.default_rng()
)
  cplx = T <: Complex

  τ_0 = ustrip(u"ns", inv(fs))
  d = ustrip(u"m", distance)

  B1 = mp.k_1 * d + mp.c_1 + rand(rng, mp.z_1)
  B2 = mp.k_2 * d + mp.c_2 + rand(rng, mp.z_2)

  # Not calculating path loss; we leave that out so we can use this with
  # other path loss models.

  h = Array{T}(undef, N)
  for k in 1:N
    τ_k = (k - 1) * τ_0

    a_bar = B1 * exp(-B2 * τ_k)

    μ = rand(rng, mp.μ)
    ω = mp.k_0 * a_bar^2

    ampl = rand(rng, Nakagami(μ, ω))

    if cplx
      phase = cispi(rand(rng, Uniform(-1.0, 1.0)))
      h[k] = ampl * phase
    else
      h[k] = ampl
    end
  end

  # TODO: not sure if this is the normalization I want. I want to make sure
  # that when used as a FIR filter transfer function, the generated filter has
  # a DC gain of 1.
  h ./= sqrt(energy(h))
  h = DSP.PolynomialRatio(h, [one(T)])
end

function multipath_fading_filter(
  mp::NakagamiFadingModel,
  distance::Length,
  fs::Frequency,
  max_delay::Time;

  T::Type=ComplexF64,
  rng::Random.AbstractRNG=Random.default_rng()
)
  multipath_fading_filter(mp, distance, fs, ceil(Int, fs * max_delay); T, rng)
end

struct Multipath <: ChannelImpairment
  # Parameters defining the impairment
  fading    :: MultipathFading
  distance  :: Length
  fs        :: Frequency
  max_delay :: Time

  # Precomputed data (2 reasons: less processing later, also locks in specific RNG output
  # to support repair!)
  filter    :: DSP.FilterCoefficients

  function Multipath(
    fading::MultipathFading,
    distance::Length,
    fs::Frequency,
    max_delay::Time=100u"ns";

    T::Type=ComplexF64
  )
    filter = multipath_fading_filter(fading, distance, fs, max_delay; T)
    new(fading, distance, fs, max_delay, filter)
  end
end

function impair(x::SignalVector{<:Complex}, m::Multipath)
  DSP.filt(m.filter, x)
end
