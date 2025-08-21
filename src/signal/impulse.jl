
function impulse!(
    dest::AbstractArray{T,N};

    dim::Int = N,
    offset::Int = 0) where {T,N}

  fill!(dest, zero(T))

  # TODO: support fractional offset?
  i = 1 - offset
  if i >= 0 && i < size(dest, N)
    fill!(selectdim(dest, dim, i), one(T))
  end

  dest
end

function impulse(
    sz::Union{Int, Tuple{Vararg{Int}}},
    T::Type=Int;

    dim::Int = length(sz),
    offset::Int = 0)

  dest = Array{T}(undef, sz)
  impulse!(dest; dim, offset)
end

# TODO: configurable impulse time, including fractional times
function impulse(
    fs::Frequency,
    T::Type=Int;

    other_axes::AbstractVector{Union{AbstractArray,Axis}}=Union{AbstractArray,Axis}[],

    time_start::Time=0s)

  N = length(other_axes) + 1
  frame_size = map(length, other_axes)
  offset::Int = 0
  function generate(frames::Int, step::Int)
    chunk = Array{T}(undef, (frame_size..., frames))
    impulse!(chunk; offset)
    offset += step
    chunk
  end
  time_step = invert_time_unit(inv(fs)) |> unit(time_start)
  SignalStream{T,N}(generate; stream_axis_name=:time, stream_axis_start=time_start, stream_axis_step=time_step, other_axes)
end
