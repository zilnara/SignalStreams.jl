
function Base.map(f::Function, x::SignalArray)
  p = unwrap_meta_array(x)
  axes = parent(p).axes
  SignalArray(map(f, p), axes, getmeta(p))
end

Base.real(x::SignalArray) = map(real, x)
Base.imag(x::SignalArray) = map(imag, x)

