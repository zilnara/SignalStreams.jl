
export SignalMeta
export AxisOrigin
export DroppedFrames
export CharacteristicImpedance
export UnitReference

# Subtypes of SignalMeta MUST implement:
#   - signal_meta_key(::Type{T})::Symbol
#         * returns the symbol used as dictionary key for the metadata type
# Additionally, they MAY want to implement:
#   - summarize_signal_meta(io::IO, ::Symbol, x::T)::Nothing
#         * display the metadata nicely
# TODO define a way for metadata to control merging of multiple segments?
# TODO define a way for metadata to control what is preseved on `similar`
abstract type SignalMeta end

function signal_meta_key end
function summarize_signal_meta end

# For convenience, allow `signal_meta_key` on values
signal_meta_key(x::SignalMeta) = signal_meta_key(typeof(x))

# Allow construction of `SignalMeta` values using subtype constructors
function SignalMeta(T::Type{<:SignalMeta}, values...)
  if values isa Tuple{Tuple}
    values = values[1]
  # TODO: convert to RX rates, apply RX quadrature error
  end

  if values isa Tuple{T}
    return values[1]
  end

  if applicable(T, values...)
    return T(values...)
  else
    throw(DomainError("$T cannot be constructed from $(typeof(values))"))
  end
end

# Allow construction of `SignalMeta` values by metadata key, invoking the appropriate
# subtype constructor
SIGNAL_META_TYPES = Dict{Symbol, Type{<:SignalMeta}}()
function SignalMeta(key::Symbol, values...)
  if !haskey(SIGNAL_META_TYPES, key)
    throw(ArgumentError("Unknown signal metadata key $(repr(key))"))
  end

  T = SIGNAL_META_TYPES[key]
  SignalMeta(T, values...)
end

# When a stream's axis values are very far from the origin of the dimension,
# and floating point types are used to represent the values, then precision can be lost.
# This metadata field supplies an alternate value for the origin of the main axis.
# TODO: consider supporting other axes too?
struct AxisOrigin <: SignalMeta
  origin :: Union{Quantity, Tuple{Vararg{Quantity}}}
end
signal_meta_key(::Type{AxisOrigin}) = :axis_origin
function summarize_signal_meta(io::IO, ::Symbol, x::AxisOrigin)
  println(io, get(io, :line_prefix, ""), "Axis origin: ", x.origin)
end

struct CharacteristicImpedance <: SignalMeta
  z0::Impedance
end
signal_meta_key(::Type{CharacteristicImpedance}) = :z0
function summarize_signal_meta(io::IO, ::Symbol, m::CharacteristicImpedance)
  println(io, get(io, :line_prefix, ""), "Characteristic Impedance: ", m.z0)
end

struct DroppedFrames <: SignalMeta
    dropped::Int
end
SignalStreams.signal_meta_key(::Type{DroppedFrames}) = :dropped_frames
function SignalStreams.summarize_signal_meta(io::IO, ::Symbol, x::DroppedFrames)
    println(io, get(io, :line_prefix, ""), "Dropped frames: ", x.dropped)
end

struct UnitReference <: SignalMeta
  # The real world quantity that the signal represents when the sampled value equals `ref_level`.
  # This could be a power, a voltage, a temperature, etc; whatever it is that the signal measures.
  ref_level :: Quantity

  # The signal level (numerical value in the same space as signal samples) used as reference to
  # relate real-world amplitude and/or power measurements to the sampled values. This could be
  # anything, but common choices might include full-scale, LSB, 1.0, or whatever value maps
  # to some real world quantity such as 0 dBm. In any case, this together with `ref_scale` gives
  # enough information to relate the signal to some real-world measurement.
  ref_scale :: Real

  # This information is explicitly NOT a statement that the sampling is linear. It would typically
  # NOT be for most signals: the reference level will typically be signal power (such as 0dBm), and
  # the scale would be some reference value such as 1.0.

  # TODO: track the dimensional scaling power?
end

UnitReference(ref_level::Quantity) = UnitReference(ref_level, 1)

signal_meta_key(::Type{UnitReference}) = :units
function summarize_signal_meta(io::IO, ::Symbol, x::UnitReference)
  if x.ref_scale == 1
    println(io, get(io, :line_prefix, ""), "Units: $(x.ref_level)")
  else
    println(io, get(io, :line_prefix, ""), "Units: $(x.ref_level) at scale $(x.ref_scale)")
  end
end

ref_level(x::UnitReference) = x.ref_level
ref_scale(x::UnitReference) = x.ref_scale

struct FullScaleReference <: SignalMeta
  full_scale :: Number
end

signal_meta_key(::Type{FullScaleReference}) = :full_scale
function summarize_signal_meta(io::IO, ::Symbol, x::FullScaleReference)
  println(io, get(io, :line_prefix, ""), "Full-scale value: $(x.full_scale)")
end

function signal_meta_register(T::Type{<:SignalMeta})
  SIGNAL_META_TYPES[signal_meta_key(T)] = T
end

for T in [AxisOrigin, CharacteristicImpedance, DroppedFrames, UnitReference, FullScaleReference]
  signal_meta_register(T)
end
