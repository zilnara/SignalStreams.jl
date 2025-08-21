
struct QuadratureError <: ChannelImpairment
  dc_offset :: Number
  i_vector :: Complex
  q_vector :: Complex
end

function impair!(x::AbstractArray, err::QuadratureError)
  @. x = err.dc_offset + real(x) * err.i_vector + imag(x) * err.q_vector
  x
end

function impair!(x::Union{Stream, SignalStream}, err::QuadratureError)
  f(iq) = err.dc_offset + real(iq) * err.i_vector + imag(iq) * err.q_vector
  map(f, x)
end

function repair!(x, err::QuadratureError)
  # TODO: there may be better ways of doing this, from a numerical stability perspective if nothing else
  # Though in practice, this should be a pretty well-conditioned matrix (if it's not, your RF system is kinda insane)
  M = [err.i_vector.re err.q_vector.re;
       err.i_vector.im err.q_vector.im]
  M = inv(M)
  i_vector = Complex(M[1,1], M[2,1])
  q_vector = Complex(M[1,2], M[2,2])
  dc_offset = -real(err.dc_offset) * i_vector - imag(err.dc_offset) * q_vector

  impair!(x, QuadratureError(dc_offset, i_vector, q_vector))
end

