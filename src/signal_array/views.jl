
using Base: @propagate_inbounds, ViewIndex, AbstractCartesianIndex
@propagate_inbounds Base.view(x::SignalArray, idxs::ViewIndex...) = SignalArray(view(unwrap_meta_array(x), idxs...))
@propagate_inbounds Base.view(x::SignalArray, idxs::Union{ViewIndex,AbstractCartesianIndex}...) = SignalArray(view(unwrap_meta_array(x), idxs...))
@propagate_inbounds Base.view(x::SignalArray, idxs...) = SignalArray(view(unwrap_meta_array(x), idxs...))

@propagate_inbounds Base.setindex!(x::SignalArray, i...) = setindex!(unwrap_axis_array(x), i...)

@propagate_inbounds Base.getindex(x::SignalArray, i::Int...) = getindex(unwrap_axis_array(x), i...)

@propagate_inbounds function Base.getindex(x::SignalArray, i...)
  # TODO: actually properly detect whether the result is _supposed_ to be wrapped
  y = getindex(unwrap_axis_array(x), i...)
  if y isa AxisArray
    SignalArray(MetaArray(getmeta(x), y))
  else
    y
  end
end

@propagate_inbounds function Base.getindex(x::SignalArray; kwargs...)
  # TODO: actually properly detect whether the result is _supposed_ to be wrapped
  y = getindex(unwrap_axis_array(x); kwargs...)
  if y isa AxisArray
    SignalArray(MetaArray(getmeta(x), y))
  else
    y
  end
end

@propagate_inbounds Base.setindex!(x::SignalArray; kwargs...) = setindex!(unwrap_axis_array(x); kwargs...)

function Base.transpose(x::SignalMatrix)
  p = unwrap_meta_array(x)      # p::MetaArray
  m = getmeta(p); p = parent(p) # p::AxisArray
  SignalArray(MetaArray(m, transpose(p)))
end

function Base.permutedims(x::SignalMatrix)
  p = unwrap_meta_array(x)      # p::MetaArray
  m = getmeta(p); p = parent(p) # p::AxisArray
  SignalArray(MetaArray(m, permutedims(p)))
end

function Base.permutedims(x::SignalMatrix, perm)
  p = unwrap_meta_array(x)      # p::MetaArray
  m = getmeta(p); p = parent(p) # p::AxisArray
  SignalArray(MetaArray(m, permutedims(p, perm)))
end

Unitful.ustrip(x::SignalArray) = SignalArray(ustrip(parent(x)), getaxis(x), getmeta(x))

function _fftshift(x::SignalArray{T,N}, dim=Tuple(1:N); fn::Function=fftshift) where {T,N}
  data = fn(parent(x), dim)
  meta = getmeta(x)

  axes = collect(AxisArrays.axes(x))
  for d in dim
    ax = axes[d]
    if ax isa Axis
      axes[d] = Axis{AxisArrays.axisname(ax)}(fn(ax.val))
    else
      axes[d] = fn(ax)
    end
  end
  axes = Tuple{Vararg{Union{Axis,AbstractArray}}}(axes)

  SignalArray(data, axes, meta)
end

function AbstractFFTs.fftshift(x::SignalArray{T,N}, dim=Tuple(1:N)) where {T,N}
  _fftshift(x, dim; fn=fftshift)
end

function AbstractFFTs.ifftshift(x::SignalArray{T,N}, dim=Tuple(1:N)) where {T,N}
  _fftshift(x, dim; fn=ifftshift)
end

