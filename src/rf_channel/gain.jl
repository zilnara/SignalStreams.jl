
# TODO: improve handling of gain (support specifying in terms of amplitude or power gain, with
# awareness of characteristic impedance, reference levels, unit scaling, etc)
struct AmplitudeGain <: ChannelImpairment
  gain :: Real
end

function impair!(x::AbstractArray, y::AmplitudeGain)
  x *= y.gain
end

function impair!(x::SignalStream, y::AmplitudeGain)
  y = y.gain
  map(s -> s * y, x)
end

function repair!(x::Union{AbstractArray, SignalStream}, y::AmplitudeGain)
  impair!(y, AmplitudeGain(inv(y.gain)))
end

