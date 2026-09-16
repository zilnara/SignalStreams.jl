# Types related to signal metadata, and functions for manipulating signal metadata
export SignalArray, Axis
export SignalVector, SignalMatrix

const RawSignalArray{T, N, A, Ax} = MetaArray{AxisArray{T, N, A, Ax}, Dict{Symbol, SignalMeta}, T, N}
struct SignalArray{T, N, A, Ax} <: AbstractArray{T, N}
  parent::RawSignalArray{T, N, A, Ax}

  function SignalArray(x::RawSignalArray{T, N, A, Ax}) where {A, T, N, Ax}
    new{T, N, A, Ax}(x)
  end

  function SignalArray(
    x::AbstractArray,
    axes::Tuple{Vararg{Union{AbstractVector, Axis}}},
    metadata::Dict{Symbol,SignalMeta}
  )
    if !isempty(axes)
      # If axes are specified, make sure they are compatible with the data
      data_sz = size(x); data_nd = length(data_sz)
      axes_nd = length(axes)
      @assert data_nd == axes_nd "SignalArray data dimensionality does not match axis dimensionality ($data_nd vs $axes_nd)"
      for (dim, dim_sz) in enumerate(size(x))
        ax = axes[dim]
        if ax isa AbstractArray
          ax_sz = length(ax)
        else
          ax_sz = length(ax.val)
        end
        @assert dim_sz == ax_sz "SignalArray data dimensions do not match corresponding axis dimensions ($ax has $ax_sz indices, but data has $dim_sz indices in dimension $dim)"
      end
    end

    SignalArray(MetaArray(metadata, AxisArray(x, axes)))
  end

  function SignalArray(
    x::AbstractArray,
    axes::Tuple{Vararg{Union{AbstractVector, Axis}}},
    metadata::SignalMeta...;

    kw_metadata...
  )
    meta_dict = Dict{Symbol, SignalMeta}()

    for m in metadata
      meta_dict[signal_meta_key(m)] = m
    end

    for k in keys(kw_metadata)
      meta_dict[k] = SignalMeta(k, kw_metadata[k]);
    end

    SignalArray(x, axes, meta_dict)
  end
end

function SignalArray(
  x::AbstractArray,
  axes::Union{AbstractVector, Axis}...;

  metadata...
)
  SignalArray(x, axes; metadata...)
end

const SignalVector{T} = SignalArray{T, 1}
const SignalMatrix{T} = SignalArray{T, 2}

unwrap_meta_array(x::SignalArray) = getfield(x, :parent)
unwrap_axis_array(x::SignalArray) = parent(unwrap_meta_array(x))
Base.parent(x::SignalArray) = parent(unwrap_axis_array(x))

Base.similar(x::SignalArray) = SignalArray(similar(unwrap_meta_array(x)))
Base.similar(x::SignalArray, axs::Union{AbstractVector, Axis}...) = similar(x, axs)
function Base.similar(x::SignalArray, axs::Tuple{Vararg{Union{AbstractVector,Axis}}})
  SignalArray(similar(parent(x), Tuple(map(length, axs)...)), axs, getmeta(x))
end

# Base.eltype(x::SignalArray{T}) where {T} = T
# Base.ndims(x::SignalArray{T, N}) where {T, N} = N
Base.size(x::SignalArray) = size(unwrap_meta_array(x))

MetaArrays.getmeta(x::SignalArray) = getmeta(unwrap_meta_array(x))

Base.hasproperty(x::SignalArray, name::Symbol) = haskey(getmeta(x), name)
Base.getproperty(x::SignalArray, name::Symbol) = getmeta(x)[name]

Base.hasproperty(x::SignalArray, T::Type{<:SignalMeta}) = hasproperty(x, signal_meta_key(T))
Base.getproperty(x::SignalArray, T::Type{<:SignalMeta}) = getproperty(x, signal_meta_key(T))

# TODO: potential upstream fix; MetaArray doesn't define propertynames
Base.propertynames(x::SignalArray) = keys(getmeta(x))

AxisArrays.axes(x::SignalArray) = AxisArrays.axes(unwrap_axis_array(x))
AxisArrays.axes(x::SignalArray, d::Int) = AxisArrays.axes(unwrap_axis_array(x), d)
getaxis = AxisArrays.axes

AxisArrays.axisnames(x::SignalArray) = axisnames(unwrap_axis_array(x))
AxisArrays.axisvalues(x::SignalArray) = axisvalues(unwrap_axis_array(x))

Base.copy(x::SignalArray) = SignalArray(copy(unwrap_meta_array(x)))

function Base.summary(io::IO, x::SignalArray)
  T = eltype(x)
  N = ndims(x)
  println(io, "$N-dimensional SignalArray{$T,$N,...} with axes:")
  for (name, val) in zip(axisnames(x), axisvalues(x))
      print(io, "    :$name, ")
      show(IOContext(io, :limit=>true), val)
      println(io)
  end

  m = getmeta(x)
  if !isempty(m)
    println(io, "And metadata:")

    meta_io = IOContext(io, :line_prefix => "    ")
    for key in keys(m)
      if applicable(summarize_signal_meta, io, key, m[key])
        summarize_signal_meta(meta_io, key, m[key])
      else
        print(io, "    ");
        print(io, ":$key, ")
        show(IOContext(io, :limit=>true), m[key])
        println(io)
      end
    end
  end

  print(io, "And data, a ", summary(parent(x)))
end
