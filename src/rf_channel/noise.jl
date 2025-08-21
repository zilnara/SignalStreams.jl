
struct AWGN <: ChannelImpairment
  # if no units are specified, noise is assumed to be a unitless amplitude
  level:: Union{Real, Quantity{<:Real}, Power}
end

function _awgn_amplitude(u::Unitful.Units, m::Dict{Symbol, SignalMeta}, y::AWGN)
  if y.level isa Power
    if u isa Unitful.VoltageUnits
      # Voltage units; look for a characteristic impedance; assume 50 ohms if not found
      k = signal_meta_key(CharacteristicImpedance)
      if haskey(m, k)
        z0 = m[k].z0
      else
        z0 = 50u"Ω"
      end

      return ustrip(u, sqrt(y.level * z0))
    elseif u^2 isa Unitful.PowerUnits
      # root-power units; just take the root of the level
      return sqrt(ustrip(u^2, y.level))
    end

    # fall back to using ReferenceLevel metadata
    error("TODO")
  elseif y.level isa Quantity
    return ustrip(u, y.level)
  else
    return y.level
  end
end

function impair!(x::SignalArray{T,N}, y::AWGN) where {T,N}
  u = unit(T)
  ampl = _awgn_amplitude(u, getmeta(x), y)

  noise = awgn(length(x), ampl; Tx = ustrip(T))
  if N != 1
    noise = reshape(noise, size(x))
  end
  ustrip(x) .+= noise

  x
end

function impair!(x::SignalStream{T,N}, y::AWGN) where {T,N}
  u = unit(T)
  ampl = _awgn_amplitude(u, x.metadata, y)

  similar(x) do ch
    while true
      chunk = try_take_chunk!(x.stream)
      if ismissing(chunk)
        break
      end
      noise = awgn(length(chunk), ampl; Tx = ustrip(T))
      if N != 1
        noise = reshape(noise, size(chunk))
      end
      put!(ch, chunk + noise * u)
    end
  end
end

# TODO: support more stuff. More types of noise, more data types (AbstractVector, etc), and so on
