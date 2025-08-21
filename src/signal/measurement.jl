
# TODO: support measurements on Stream{T,N}
# TODO: support measurements on SignalArray{T, N}
# TODO: make signals carry information about their scale/units, so these can return W, mW, dBm, etc

export power, power_db
power(x::AbstractArray; dims=:) = mean(abs2, x; dims)
power_db(x::AbstractArray; dims=:) = pow2db.(power(x; dims))

function power(x::SignalArray; dims=:)
  y = mean(abs2, parent(x); dims)
  if hasproperty(x, :z0)
    y /= x.z0.z0
  end

  if (dims == :)
    y
  else
    ax_names = axisnames(x)
    ax_values = axisvalues(x)
    ax = []
    for (dim, name) in enumerate(ax_names)
      if dim in dims
        push!(ax, Axis{name}(1:1))
      else
        push!(ax, Axis{name}(ax_values[dim]))
      end
    end

    SignalArray(y, ax...; getmeta(x)...)
  end
end

export energy, energy_db
energy(x::AbstractArray; dims=:) = sum(abs2, x; dims)
energy_db(x::AbstractArray; dims=:) = pow2db(energy(x; dims))

export energy_density, energy_density_db
energy_density(x::AbstractArray; fs=framerate(x), dims=:) = sum(abs2, x; dims) ./ fs
energy_density_db(x::AbstractArray; fs=framerate(x), dims=:) = pow2db.(energy_density(x; fs, dims))

export crest_factor, papr
crest_factor(x::AbstractVector) = maximum(abs.(x .- mean(x))) / rms(x)
papr(x::AbstractVector) = amp2db(crest_factor(x))

export power_density, power_density_db
power_density(x::AbstractVector; fs=framerate(x)) = power(x) / ustrip(Hz, fs)
power_density_db(x::AbstractVector; fs=framerate(x)) = power_db(x) - pow2db(ustrip(Hz, fs))
