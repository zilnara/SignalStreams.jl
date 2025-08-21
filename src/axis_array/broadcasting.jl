
# TODO: gate this stuff behind a sanity check that skips defining it if 
# AxisArrays already has its own (currently it doesn't, but it could get updated)

module AxisArrayBroadcasts
  using AxisArrays

  struct AxisArrayStyle{S} <: Base.BroadcastStyle end

  wrap_style(::S) where S <: Broadcast.BroadcastStyle = AxisArrayStyle{S}()
  wrap_style(x::Broadcast.Unknown) = x

  function Base.BroadcastStyle(::Type{AxisArray{T,N,D,Ax}}) where {T,N,D,Ax}
    wrap_style(Base.BroadcastStyle(D))
  end

  function Broadcast.BroadcastStyle(::AxisArrayStyle{A}, ::AxisArrayStyle{B}) where {A,B}
    wrap_style(Broadcast.BroadcastStyle(A(),B()))
  end

  function Broadcast.BroadcastStyle(::AxisArrayStyle{A},b::B) where {A,B<:Broadcast.BroadcastStyle}
    a = A()
    left = wrap_style(Broadcast.BroadcastStyle(a,b))
    if !(left isa Broadcast.Unknown)
      left
    else
      wrap_style(Broadcast.BroadcastStyle(b,a))
    end
  end

  function Base.copy(bc::Broadcast.Broadcasted{<:AxisArrayStyle{S}}) where {S}
    data = copy(Broadcast.Broadcasted{S}(bc.f, bc.args, bc.axes))
    axes = collect_axes(data, bc)
    AxisArray(data, axes)
  end

  function collect_axes(data::AbstractArray, bc::Broadcast.Broadcasted)
    axes = Axis[]

    N = ndims(data)
    for n in 1:N
      push!(axes, collect_axis(n, Base.axes(data, n), bc.args))
    end

    Tuple{Vararg{Axis,N}}(axes)
  end

  function collect_axis(dim::Int, base_axis::AbstractUnitRange{<:Integer}, inputs::Tuple)
    name::Union{Missing,Symbol} = missing
    axis = missing

    for input in inputs
      if ndims(input) < dim
        continue
      end

      if applicable(AxisArrays.axes, input, dim)
        ax = AxisArrays.axes(input, dim)
        ax_name = AxisArrays.axisname(ax)
        if ismissing(name)
          name = ax_name
        elseif ax_name != name
          @warn "Axis names ($ax_name and $name) do not match"
        end

        if ismissing(axis)
          axis = ax.val
        elseif ax.val != axis
          # TODO: more checking, more flexible matching, etc
          error("Axes are not compatible ($(ax.val) != $axis)")
        end
      end
    end

    if ismissing(axis)
      axis = base_axis
    end

    if ismissing(name)
      name = AxisArrays.defaultdimname(dim)
    end

    Axis{name}(axis)
  end

  function Base.copyto!(dest::AbstractArray, bc::Broadcast.Broadcasted{<:AxisArrayStyle{S}}) where S
    copyto!(dest, Broadcast.Broadcasted{S}(bc.f, bc.args, bc.axes))
  end

  function Base.copyto!(dest::AxisArray, bc::Broadcast.Broadcasted{Nothing})
    # TODO: can/should we check axes of the args?
    copyto!(parent(dest),bc)
  end

  # TODO: override anything else? broadcasted, instantiate, etc?
end # module AxisArrayBroadcasts

