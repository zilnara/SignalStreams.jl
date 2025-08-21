
# TODO: cover more types. DSP library's overloading makes this kinda awful
# TODO: adjust time axes based on filter delay?

function DSP.filt(f::DSP.PolynomialRatio{:z}, x::SignalArray)
  y = filt(f, parent(x))
  m = getmeta(x)
  ax = getaxes(x)
  SignalArray(y, ax, m)
end

function Multirate.filt(state::Multirate.Channelizer, x::AbstractVector{<:Quantity})
  x, u = ustrip(x), unit(eltype(x))
  Multirate.filt(state, x) * u
end

function Multirate.filt(state::Multirate.Channelizer, x::SignalVector)
  y = Multirate.filt(state, parent(x))

  N = state.Nchannels
  ax1_orig, = axisvalues(x)
  ax1 = ax1_orig[1:N:end]

  fs = invert_time_unit(inv(step(ax1)))
  fch = invert_time_unit(inv(step(ax1)))
  ax2 = ((0:N-1) .- N÷2) .* fch

  SignalArray(transpose(ifftshift(y, 1)), ax1, ax2; getmeta(x)...)
end
