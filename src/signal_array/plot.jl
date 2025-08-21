
@recipe function f(x::SignalVector{<:Real})
  axisvalues(x)[1], unwrap_meta_array(x)
end

@recipe function f(x::SignalVector{<:Complex})
  axisvalues(x)[1], hcat(real(x), imag(x))
end

@recipe function f(x::SignalMatrix; fftshift_dims=missing, cscale=missing, crange=:auto, cscale_log_step=10)
  if ismissing(cscale)
    cscale = get(plotattributes, :seriestype, :heatmap) == :heatmap ? :log : :auto
  end
  if cscale == :log
    # TODO: smarter unit handling, convert voltage to power using Z0, etc
    x = pow2db.(abs2.(x))

    if crange == :auto
      crange = 60
    end
  elseif cscale != :auto
    # TODO: handle complex vs real, accounting for Quantity{<:Real} !<: Real
  end

  # TODO decide whether/how to transpose data?

  _fftshift_dims = Int[]
  for (dim, guide_attr) in enumerate([:yguide, :xguide])
    ax = getaxis(x, dim)

    T = eltype(ax.val)
    if T <: Frequency
      get!(plotattributes, guide_attr, "Frequency")
    elseif T <: Time
      get!(plotattributes, guide_attr, "Time")
    end

    if ax.val isa Frequencies
      push!(_fftshift_dims, dim)
    end
  end
  if ismissing(fftshift_dims)
    fftshift_dims = _fftshift_dims
  end
  if !isempty(fftshift_dims)
    x = fftshift(x, _fftshift_dims)
  end

  (cmin, cmax) = extrema(parent(x))
  if cscale == :log
    cmax = ceil(cmax / cscale_log_step) * cscale_log_step
    cmin = floor(cmin / cscale_log_step) * cscale_log_step
  end
  if crange != :auto
    cmin = max(cmax - crange, cmin)
  end
  cmin = min(cmin, cmax - eps(cmax))
  clims --> (cmin, cmax)
  colormap --> :deepsea

  axisvalues(x)[2], axisvalues(x)[1], parent(x)
end

