
abstract type ChannelImpairment end

# Simulate transferring a signal through a channel with the given impairment
# TODO: maybe rename this, these are more accurately "signal transformations" - not everything is an impairment or explicitly channel-related
# TODO: expand this to a more comprehensive system for symbolic manipulation of signal transformations: simplify, optimize, etc
function impair! end

# Simulate attempting to repair a signal with a known impairment.
# This is _NOT_ necessarily expected to succeed. For example, when adding AWGN
# to a signal, there's pretty much nothing that can be repaired without additional
# knowledge of the original signal.
# 
# These functions are optional; if not implemented, the corresponding function on
# lists of impairments will be skipped.
function repair! end

impair(x, impairment::ChannelImpairment) = impair!(copy(x), impairment)
repair(x, impairment::ChannelImpairment) = repair!(copy(x), impairment)

impair(x, impairments::AbstractArray{<:ChannelImpairment}) = impair!(copy(x), impairments)
function impair!(x, impairments::AbstractArray{<:ChannelImpairment})
  for impairment in impairments
    impair!(x, impairment)
  end
  x
end

repair(x, impairments::AbstractArray{<:ChannelImpairment}) = repair!(copy(x), impairments)
function repair!(x, impairments::AbstractArray{<:ChannelImpairment})
  for impairment in reverse(impairments)
    if applicable(repair!, x, impairment)
      repair!(x, impairment)
    elseif !applicable(impair!, x, impairment)
      # this should at least be implemented.
      # Intentionally try to call it, so we get a reasonable MethodError for the user.
      impair!(x, impairment)
    end
  end
  x
end

# TODO: additional impairments for:
#   path loss, fading
#   various types of noise
#   quantization
#   various types of spur
#   Phase noise / jitter
#   combined doppler multipath (different freq shift for different paths)
#   amplifier nonlinearity
#   gilbert cell nonlinearity
#   upconverter/downconverter aliasing
#   AFE DUC/DDC aliasing
#   differential imbalance in analog signals, including differential i/q baseband
#   Various types of interference
#       switch-mode power supply
#       microwave oven, car spark plugs, generic digital unintentional emitters
#       modulated signals of various kinds
#       pre-recorded interference from I/Q files
#   analog filtering, including support for IBIS files from vendors
