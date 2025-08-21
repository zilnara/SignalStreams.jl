
gray_encode(n::Integer) = xor(n, n >> 1)
function gray_decode(n::Integer)
  mask = n
  while mask > 0
    mask >>= 1
    n = xor(n, mask)
  end
  n
end

gray_permute(x::AbstractVector) = x[1 .+ gray_encode.(0:length(x)-1)]
gray_unpermute(x::AbstractVector) = x[1 .+ gray_decode.(0:length(x)-1)]

