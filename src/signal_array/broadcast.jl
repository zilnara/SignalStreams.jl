
# TODO: handle axes better - especially when broadcasting across multiple arrays.
#         should check for axis agreement, and propagate the axes.

# Handle broadcasting. pretty much just delegate everything to the parent.
struct SignalArrayStyle{S} <: Broadcast.BroadcastStyle end

signal_array_style(::S) where S <: Broadcast.BroadcastStyle = SignalArrayStyle{S}()
signal_array_style(x::Broadcast.Unknown) = x

function Broadcast.BroadcastStyle(::Type{<:SignalArray{T, N, A, Ax}}) where {T, N, A, Ax}
  Parent = RawSignalArray{T, N, A, Ax}
  signal_array_style(Broadcast.BroadcastStyle(Parent))
end

function Broadcast.BroadcastStyle(::SignalArrayStyle{A}, ::SignalArrayStyle{B}) where {A,B}
  signal_array_style(Broadcast.BroadcastStyle(A(),B()))
end

function Broadcast.BroadcastStyle(::SignalArrayStyle{A},b::B) where {A,B<:Broadcast.BroadcastStyle}
  a = A()
  left = signal_array_style(Broadcast.BroadcastStyle(a,b))
  if !(left isa Broadcast.Unknown)
    left
  else
    signal_array_style(Broadcast.BroadcastStyle(b,a))
  end
end

function Base.copy(bc::Broadcast.Broadcasted{<:SignalArrayStyle{S}}) where {S}
  bc_ = Broadcast.Broadcasted{S}(bc.f, bc.args, bc.axes)
  SignalArray(copy(bc_))
end

function Base.copyto!(dest::AbstractArray, bc::Broadcast.Broadcasted{<:SignalArrayStyle{S}}) where S
  copyto!(dest, Broadcast.Broadcasted{S}(bc.f, bc.args, bc.axes))
end

function Base.copyto!(dest::SignalArray, bc::Broadcast.Broadcasted{Nothing})
  copyto!(unwrap_meta_array(dest),bc)
end

try_unwrap_(x) = x
try_unwrap_(x::SignalArray) = unwrap_meta_array(x)

function signal_broadcasted(bc::Broadcast.Broadcasted{S}) where S
  Broadcast.Broadcasted{SignalArrayStyle{S}}(bc.f, bc.args, bc.axes)
end  
signal_broadcasted(result) = SignalArray(result)

function Broadcast.broadcasted(::SignalArrayStyle{S}, f, xs...) where S
  bc = Broadcast.broadcasted(S(), f, try_unwrap_.(xs)...)
  signal_broadcasted(bc)
end

function Base.Broadcast.instantiate(bc::Broadcast.Broadcasted{M}) where {S,M <: SignalArrayStyle{S}}
  inst = Broadcast.instantiate(Broadcast.Broadcasted{S}(bc.f, bc.args, bc.axes))
  Broadcast.Broadcasted{M}(inst.f, inst.args, inst.axes)
end
