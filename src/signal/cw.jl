
# TODO: support phase_start and phase_step as Array{..., N-1}, with broadcasting (proper broadcasting would be especially useful in `freq_shift!`)
# TODO: support real-valued outputs
# TODO: support phase noise
export cw, cw!

function cw!(
    dest::AbstractArray{Tx, N},
    phase::AbstractVector{<:Real};

    dim::Int=N) where {Tx <: Complex, N}

  for (i, x) in pairs(IndexCartesian(), dest)
    j = i[dim]
    dest[i] = cispi(phase[j])
  end

  dest
end

function cw!(
    dest::AbstractArray{Tx, N},
    phase::AbstractVector{<:Real};

    dim::Int=N) where {Tx <: Quantity{<:Complex}, N}

  for (i, x) in pairs(IndexCartesian(), dest)
    j = i[dim]
    dest[i] = cispi(phase[j]) * unit(Tx)
  end

  dest
end

function cw!(
    dest::AbstractArray{Tx, N},
    phase::AbstractVector{<:Real},
    amplitude; # TODO: figure out better types here?

    dim::Int=N) where {Tx <: Union{Complex, Quantity{<:Complex}}, N}

  for (i, x) in pairs(IndexCartesian(), dest)
    j = i[dim]
    dest[i] = cispi(phase[j]) * amplitude
  end

  dest
end

function cw_phase(
    phase_start::Angle,
    phase_step::Angle,
    n::Int,
    offset::Int=0;

    Tphase::Type{<:Real}=Float64)

  phase_start_hc = Tphase(ustrip(hc, phase_start))
  phase_step_hc = Tphase(ustrip(hc, phase_step))

  if offset != 0
    phase_start_hc += offset * phase_step_hc
  end

  StepRangeLen(phase_start_hc, phase_step_hc, n)
end

function cw!(
    dest::AbstractArray{Tx,N},
    amplitude=nothing; # TODO: figure out better types here?

    dim::Int=N,
    offset::Int=0,

    phase_start::Angle=0hc,
    phase_step::Angle,

    Tphase::Type{<:Real}=Float64) where {Tx <: Union{Complex, Quantity{<:Complex}}, N}

  phase = cw_phase(phase_start, phase_step, size(dest, dim), offset; Tphase)
  if isnothing(amplitude)
    @inline cw!(dest, phase; dim)
  else
    @inline cw!(dest, phase, amplitude; dim)
  end

  dest
end

function cw!(
    dest::AbstractArray{Tx,N},
    fs::Frequency,
    freq::Frequency,
    amplitude=nothing; # TODO: figure out better types here?

    dim::Int=ndims(dest),
    offset::Int=0,

    phase_start::Angle=0hc,

    Tphase::Type{<:Real}=Float64) where {Tx <: Union{Complex, Quantity{<:Complex}}, N}

  phase_step = 2hc * ustrip(NoUnits, freq / fs)
  cw!(dest, amplitude; dim, offset, phase_start, phase_step, Tphase)
end

function cw(
    n::Union{Integer,NTuple};

    dim::Int=length(n),
    offset::Int=0,

    phase_start::Angle=0hc,
    phase_step::Angle,

    Tx::Type{<:Complex}=ComplexF64,
    Tphase::Type{<:Real}=Float64)
  @inline cw!(Array{Tx}(undef, n); dim, offset, phase_start, phase_step, Tphase)
end

function cw(
    n::Union{Integer,NTuple},
    amplitude::Tr;

    dim::Int=length(n),
    offset::Int=0,

    phase_start::Angle=0hc,
    phase_step::Angle,

    Tphase::Type{<:Real}=Float64) where {Tr <: Union{Real, Quantity{<:Real}}}
  if Tr <: Real
    Tx = Complex{float(Tr)}
  else
    # TODO: there has to be a better way to compute this type...
    Tx = typeof(zero(float(Tr)) * im)
  end

  @inline cw!(Array{Tx}(undef, n), amplitude; dim, offset, phase_start, phase_step, Tphase)
end

function cw_signal_array(
    x::Array{Tx, N},
    fs::Frequency;

    dim::Int,
    offset::Int,

    time_start::Time) where {Tx, N}

  n = size(x, dim)

  time_step = invert_time_unit(inv(fs)) |> unit(time_start)
  if offset != 0
    time_start += offset * time_step
  end
  t = StepRangeLen(time_start, time_step, n)

  axes = Union{AbstractVector, Axis}[]
  for d in 1:N
    if d == dim
      push!(axes, Axis{:time}(t))
    else
      push!(axes, Base.OneTo(size(x, d)))
    end
  end

  SignalArray(x, axes...)
end

function cw(
    sz::Union{Integer,NTuple},
    fs::Frequency,
    freq::Frequency;

    dim::Int=length(sz),
    offset::Int=0,

    phase_start::Angle=0hc,
    time_start::Time=0.0s,

    Tx::Type{<:Union{Complex,Quantity{<:Complex}}}=ComplexF64,
    Tphase::Type{<:Real}=Float64)

  x = Array{Tx}(undef, sz)
  cw!(x, fs, freq; dim, offset, phase_start, Tphase)
  cw_signal_array(x, fs; dim, offset, time_start)
end

function cw(
    sz::Union{Integer,NTuple},
    fs::Frequency,
    freq::Frequency,
    amplitude::Tr;

    dim::Int=length(sz),
    offset::Int=0,

    phase_start::Angle=0hc,
    time_start::Time=0.0s,

    Tphase::Type{<:Real}=Float64) where {Tr <: Union{Real, Quantity{<:Real}}}

  if Tr <: Real
    Tx = Complex{float(Tr)}
  else
    # TODO: there has to be a better way to compute this type...
    Tx = typeof(zero(float(Tr)) * im)
  end

  x = Array{Tx}(undef, sz)
  cw!(x, fs, freq, amplitude; dim, offset, phase_start, Tphase)
  cw_signal_array(x, fs; dim, offset, time_start)
end

function cw(
    fs::Frequency,
    freq::Frequency;

    other_axes::AbstractVector{Union{AbstractVector,Axis}}=Union{AbstractVector,Axis}[],

    phase_start::Angle=0hc,
    time_start::Time=0s,

    Tx::Type{<:Complex}=ComplexF64,
    Tphase::Type{<:Real}=Float64)
  N = length(other_axes) + 1
  frame_size = map(length, other_axes)
  offset::Int = 0
  function generate(frames::Int, step::Int)
    chunk = Array{Tx}(undef, (frame_size..., frames))
    cw!(chunk, fs, freq; offset, phase_start, Tphase)
    offset += step
    chunk
  end
  time_step = invert_time_unit(inv(fs)) |> unit(time_start)
  SignalStream{Tx,N}(generate; stream_axis_name=:time, stream_axis_start=time_start, stream_axis_step=time_step, other_axes)
end

function cw(
    fs::Frequency,
    freq::Frequency,
    amplitude::Tr;

    other_axes::AbstractVector{Union{AbstractVector,Axis}}=Union{AbstractVector,Axis}[],

    phase_start::Angle=0hc,
    time_start::Time=0s,

    Tphase::Type{<:Real}=Float64) where {Tr <: Union{Real, Quantity{<:Real}}}

  if Tr <: Real
    Tx = Complex{float(Tr)}
  else
    # TODO: there has to be a better way to compute this type...
    Tx = typeof(zero(float(Tr)) * im)
  end

  N = length(other_axes) + 1
  frame_size = map(length, other_axes)
  offset::Int = 0
  function generate(frames::Int, step::Int)
    chunk = Array{Tx}(undef, (frame_size..., frames))
    cw!(chunk, fs, freq, amplitude; offset, phase_start, Tphase)
    offset += step
    chunk
  end
  time_step = invert_time_unit(inv(fs)) |> unit(time_start)
  SignalStream{Tx,N}(generate; stream_axis_name=:time, stream_axis_start=time_start, stream_axis_step=time_step, other_axes)
end
