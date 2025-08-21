
# Add some nice stuff to Unitful

function Unitful.ustrip(T::Type{<:Quantity})
  T.parameters[1]
end

# Some additional units and a type for representing angles
# TODO: can we get this (or something equivalent) upstreamed to Unitful?
#
# It'd also be really nice if we could have a @dimension for angles.
# I understand why angles are considered dimensionless, but it'd be so useful
# to treat angle as an intentional "dimension" that happens to have invariant scale.

import Unitful: rad, °
export Angle, cycle, hc, rad, °
Unitful.register(SignalStreams)

"    cycle
\nA full circle, as a unit of angle. There are 2pi radians in a cycle.
\nDimension: [`Unitful.NoDims`](@ref)."
@unit cycle "cycle" Cycle 2pi false

"    hc
\nHalf of a circle, as a unit of angle. There are pi radians in 1hc.
\nDimension: [`Unitful.NoDims`](@ref)."
@unit hc "hc" HalfCycle pi false

const Angle = Union{
  Quantity{T, NoDims, typeof(rad)},
  Quantity{U, NoDims, typeof(°)},
  Quantity{V, NoDims, typeof(cycle)},
  Quantity{W, NoDims, typeof(hc)}
} where {T, U, V, W}

# invert_time_unit: swap s <=> Hz, without changing numerical value (by selecting a suitable SI prefix)
const _UNIT_INV_S = typeof(typeof(inv(Unitful.s)).parameters[1][1])
const _UNIT_INV_HZ = typeof(typeof(inv(Unitful.Hz)).parameters[1][1])

function invert_time_unit(U::Type{<:Unitful.Unit})
  base_unit, dims = U.parameters
  if base_unit == :Second
    _UNIT_INV_HZ
  elseif base_unit == :Hertz
    _UNIT_INV_S
  else
    U
  end
end

function invert_time_unit(u::U) where {U <: Unitful.Unit}
  V = invert_time_unit(U)
  @assert V <: Unitful.Unit
  if U == V
    return u
  end

  for (i, tens) in enumerate((0:3) .- Unitful.tens(u))
    haskey(Unitful.prefixdict, tens) && return V(tens, -u.power)
  end
  u
end

function invert_time_unit(u::Unitful.FreeUnits)
  tu = typeof(u)
  us, ds, a = tu.parameters

  us = map(invert_time_unit, us)
  Unitful.FreeUnits{us, ds, a}()
end

function invert_time_unit(x::Quantity)
  x |> invert_time_unit(Unitful.unit(x))
end

# shift_unit and si_scale adapted from a comment at:
#  https://github.com/PainterQubits/Unitful.jl/issues/240
#
# the goal here is to convert a quantity using SI prefixes to a
# reasonably human-friendly numerical scale by changing the SI
# prefix of its units. For example, 1e-5s => 10μs

function shift_unit(u::U, d, n) where {U<:Unitful.Unit}
  i₀ = floor(Int, d/n)
  d = 3i₀
  iszero(d) && return u,0
  for (i,tens) in enumerate(Unitful.tens(u) .+ (d:(-3*sign(d)):0))
      haskey(Unitful.prefixdict, tens) && return U(tens, u.power),i-1 + i₀
  end
  u,0
end

function shift_unit(u::Unitful.FreeUnits, d)
  tu = typeof(u)
  us,ds,a = tu.parameters

  uu,i = shift_unit(us[1], d, 3)

  Unitful.FreeUnits{(uu,us[2:end]...), ds, a}(),i
end

function si_scale(q::Quantity)
  v,u = ustrip(q), unit(q)
  if !iszero(v)
      u,i = shift_unit(u, log10(abs(v)))
      q = u(q)
  end
  q
end

"""
Take a quantity with potentially many si prefixes and remove them all,
returning the modified quantity and the total number of powers of ten removed.
"""
function split_si_prefix(u::Unitful.FreeUnits)
  tens::Rational = 0

  tu = typeof(u)
  us,ds,a = tu.parameters

  us = collect(Unitful.Unit, us)
  for i in eachindex(us)
    u = us[i]
    @info "" u u.tens u.power
    tens += u.tens * u.power
    us[i] = typeof(u)(0, u.power)
  end

  Unitful.FreeUnits{Tuple(us), ds, a}(),tens
end

function split_si_prefix(q::Quantity)
  v, u = ustrip(q), unit(q)
  u, tens = split_si_prefix(u)
  v * u, tens
end
