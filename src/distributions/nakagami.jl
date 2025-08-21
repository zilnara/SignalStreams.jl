
struct Nakagami{T} <: Sampleable{Univariate, Continuous}
  μ :: T
  ω :: T
  γ :: Gamma{T}

  function Nakagami(μ :: T, ω :: T) where {T}
    γ = Gamma(μ, ω / μ)
    new{T}(μ, ω, γ)
  end
end

function Distributions.rand(rng::Distributions.AbstractRNG, d::Nakagami{T}) where {T}
  sqrt(rand(rng, d.γ))
end

Distributions.mean(d::Nakagami) = gamma(d.μ + 0.5) / gamma(d.μ) * sqrt(d.ω / d.μ)
Distributions.var(d::Nakagami) = d.ω * (1 - (gamma(d.μ + 0.5) / gamma(d.μ))^2 / d.μ)
Distributions.std(d::Nakagami) = sqrt(Distributions.var(d))
