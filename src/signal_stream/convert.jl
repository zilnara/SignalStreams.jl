
# TODO: allow converting element type at the same time?

function Base.convert(::Type{SignalStream}, x::SignalArray; metadata::Dict{Symbol, SignalMeta}=Dict{Symbol,SignalMeta}())
  T = eltype(x); N = ndims(x)

  ax = getaxis(x)

  stream_axis_name = AxisArrays.axisname(ax[N])
  stream_axis = ax[N].val

  # TODO: cover other axis types?
  stream_axis_start = stream_axis[1]
  stream_axis_step = step(stream_axis)

  other_axes = Union{AbstractVector, Axis}[ax[1:N-1]...]

  offset::Int = 0
  available::Int = size(x, N)
  function generate(frames::Int, step::Int)
    frames = min(frames, available)
    chunk = selectdim(parent(x), N, offset+1:offset+frames)
    offset += step; available -= step
    chunk
  end

  SignalStream{T,N}(generate; metadata, stream_axis_name, stream_axis_start, stream_axis_step, other_axes)
end

function Base.convert(T::Type{SignalStream}, x::AbstractArray, axes...; metadata...)
  convert(T, SignalArray(x, axes...; metadata...))
end

SignalStream(x::SignalArray) = convert(SignalStream, x)

