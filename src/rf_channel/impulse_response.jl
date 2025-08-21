
struct ImpulseResponse <: ChannelImpairment
  filter    :: DSP.FilterCoefficients
end

function ImpulseResponse(fir_coeffs::AbstractArray{T}) where {T <: Number}
  ImpulseResponse(DSP.PolynomialRatio(fir_coeffs, one(T)))
end

function impair!(x::AbstractVector, y::ImpulseResponse)
  # TODO support multidimensional arrays
  # TODO identify and exploit specific cases where filtering can be done in-place
  if eltype(x) <: Quantity
    out = similar(x)
    DSP.filt!(ustrip(out), y.filter, ustrip(x))
    out
  else
    DSP.filt!(copy(x), y.filter, x)
  end
end

function impair!(x::Stream{T,1}, y::ImpulseResponse) where {T}
  if (y.filter isa DSP.PolynomialRatio) && (length(coefa(y.filter)) == 1)
    a = coefa(y.filter)[1]
    taps = coefb(y.filter) / a
    f = DSP.FIRFilter(taps)
  else
    f = DSP.D2FTFilter(y.filter)
  end

  AsyncStream{T,1}() do ch
    while true
      chunk = try_take_chunk!(x)

      if ismissing(chunk)
        break
      end

      if T <: Quantity
        out_chunk = DSP.filt(f, ustrip(chunk)) * unit(T)
      else
        out_chunk = DSP.filt(f, chunk)
      end

      put!(ch, out_chunk)
    end
  end
end

function impair!(x::SignalStream{T,1}, y::ImpulseResponse) where {T}
  s = impair!(x.stream, y)
  similar(s, x)
end
