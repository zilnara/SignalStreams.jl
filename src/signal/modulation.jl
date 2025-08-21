
export psk, qam

function psk(n::Integer; phase0::Angle=1hc/n, T::Type=ComplexF64)
  @assert ispow2(n) "TODO: handle non-power-of-2 n"

  if real(T) <: Integer
    Tcw = ComplexF64
  else
    Tcw = T
  end
  syms = cw(n; phase_start=phase0, phase_step=1cycle/n, Tx=Tcw)
  if T != Tcw
    syms = convert_signal(T, syms)
  end

  gray_unpermute(syms)
end

function qam(n::Integer, m::Integer=n; encode_x=gray_decode, encode_y=gray_decode, T::Type=ComplexF64)
  if encode_x == gray_decode && !ispow2(n)
    @warn "WARNING: default bit encoding assumes n is a power of 2, but $n is not"
  end
  if encode_y == gray_decode && !ispow2(m)
    @warn "WARNING: default bit encoding assumes m is a power of 2, but $m is not"
  end

  if real(T) <: Integer
    Tr = Float64
  else
    Tr = real(T)
  end
  n_space = LinRange{Tr}(-1, 1, n)
  m_space = LinRange{Tr}(-1, 1, n)

  syms = vec([
    complex(n_space[1+encode_x(i-1)], m_space[1+encode_y(j-1)])
    for i in 1:n, j in 1:m
  ])

  convert_signal(T, syms)
end
