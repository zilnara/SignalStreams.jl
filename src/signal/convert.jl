
function full_scale_value(T::Type{<:Number})
  if real(T) <: Integer
    typemax(signed(real(T)))
  elseif T <: Quantity
    one(real(T)) * unit(T)
  else
    one(real(T))
  end
end

function full_scale_value(x::SignalArray{T}) where {T <: Number}
  if hasproperty(x, :full_scale)
    x.full_scale.full_scale
  else
    full_scale_value(T)
  end
end

function full_scale_value(x::AbstractArray{T}) where {T<:Number}
  full_scale_value(T)
end

function clamp_signal!(x::AbstractArray{T}; limit=full_scale_value(x)) where {T <: Real}
  if T <: Signed
    clamp!(x, -limit, limit)
  else
    clamp!(x, 0, limit)
  end
end

function clamp_signal!(
    x::AbstractArray{T};

    limit=full_scale_value(x),
    circular::Bool=false) where {T <: Complex}
  Tr = real(T)
  if circular
    # TODO: check for overflow
    limit_sq = abs2(limit)
    for i in eachindex(x)
      mag_sq = abs2(x[i])
      if mag_sq > limit_sq
        x[i] *= sqrt(limit_sq / mag_sq)
      end
    end
  elseif applicable(reinterpret, Tr, x)
    clamp_signal!(reinterpret(Tr, x); limit)
  else
    lo = T <: Signed ? -limit : 0
    for i in eachindex(x)
      x[i] = T(
        clamp(x[i].re, lo, limit),
        clamp(x[i].im, lo, limit)
      )
    end
  end

  x
end

function clamp_signal!(x::AbstractArray{T}; limit=full_scale_value(x), kwargs...) where {T <: Quantity}
  limit = limit isa Quantity ? ustrip(unit(T), limit) : limit
  clamp_signal!(ustrip(x); limit, kwargs...)
  x
end

clamp_signal(x; kwargs...) = clamp_signal!(copy(x); kwargs...)

function convert_signal(OutType::Type{<:Number}, x::AbstractArray, r::RoundingMode=RoundNearest; preserve_dbfs::Bool=true)
  InType = eltype(x)
  if InType == OutType
    return x
  elseif !preserve_dbfs
    OutBase = OutType <: Quantity ? ustrip(OutType) : OutType
    if real(OutBase) <: Integer
      return round.(OutType, x, r)
    else
      return OutType.(x)
    end
  else
    in_ref = full_scale_value(x)
    out_ref = full_scale_value(OutType)

    if in_ref == out_ref
      return convert_signal(OutType, x, r; preserve_dbfs=false)
    else
      scale = Float64(out_ref / in_ref)
      return convert_signal(OutType, x * scale, r; preserve_dbfs=false)
    end
  end
end

