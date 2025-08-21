
function Base.map(f, s::SignalStream{T,N}) where {T,N}
  stream = map(f, s.stream)
  U = eltype(stream)
  SignalStream{U,N}(;
    stream,
    metadata = copy(s.metadata),
    stream_axis_name = s.stream_axis_name,
    stream_axis_start = s.stream_axis_start,
    stream_axis_step = s.stream_axis_step,
    other_axes = copy(s.other_axes),
    stream_axis_offset = Ref(s.stream_axis_offset[])
 )
end

