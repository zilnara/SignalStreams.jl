# https://github.com/hassiweb/FractionalDelayFilter.jl
# Incorporating here, as of commit 314ed40, because of DSP version conflicts

# LICENSE:
#   MIT License
#   
#   Copyright (c) 2020 hassiweb <nryk.hashimoto@gmail.com>
#   
#   Permission is hereby granted, free of charge, to any person obtaining a copy
#   of this software and associated documentation files (the "Software"), to deal
#   in the Software without restriction, including without limitation the rights
#   to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
#   copies of the Software, and to permit persons to whom the Software is
#   furnished to do so, subject to the following conditions:
#   
#   The above copyright notice and this permission notice shall be included in all
#   copies or substantial portions of the Software.
#   
#   THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
#   IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
#   FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
#   AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
#   LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
#   OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
#   SOFTWARE.

module FractionalDelayFilter

using Distributions
using LinearAlgebra
using DSP

export filtord, getfdfcoef, fdfilter, fdfilter!

function filtord(D; maxorder=-1)
    # Input arguments:
    #   - D: delay in sample
    # Output: Filter order that satisfies causal filter
    if maxorder < 0
        return convert(Int, floor(2D+1))
    else
        return min(convert(Int, floor(2D+1)), maxorder)
    end
end

function getfdfcoef(N, D)
    # Input arguments:
    #   - N: Filter Order
    #   - D: delay in sample
    # Output:
    #   - fdfcoef: Filter coefficient
    #   - M: Non-zero sample index
    
    U = vandermonde(N+1)
    Q = invcramer(U)  # inverse matrix by using Cramer's rule
    T = transmat(N)
    Qf = T*Q
    
    # Fractional delay: d
    # The first non-zero sample index: M
    d = D%1
    if mod(N,2)==0  # even
        M = convert(Int, round(D+0.5,RoundNearestTiesAway) - N/2)
    else  # odd
        M = convert(Int, floor(D) - (N-1)/2)
    end
    fdfcoef = transpose(transpose(d.^(0:N)) * Qf)
    return (fdfcoef, M)
end

function fdfilter(in, fdfcoef)
    # By using the modified Farrow structure, a value of inputted delay is updated as follow: D'=D+1
    # This means that the first value of the output of the filter is useless.
    return conv(in, fdfcoef)[2:end]
end

function fdfilter!(delayedsignal, in, fdfcoef, nonzeroindex)
    delayedsignal[1+nonzeroindex:length(in)+nonzeroindex+length(fdfcoef)-2] = conv(in, fdfcoef)[2:end]
end

function fdfilter(in::Array{T}, fdfcoef, nonzeroindex) where T
    out = zeros(T, length(in)+length(fdfcoef)-2+nonzeroindex)
    fdfilter!(out, in, fdfcoef, nonzeroindex)
    return out
end

function vandermonde(N::Int)
    out = repeat(convert.(Float64, collect(0:N-1)), 1, N)
    for n = 0:N-1
        @. out[:,n+1] ^= n
    end
    return out
end

function invcramer(in::Array{T}) where T
    N = size(in,1)
    out = zeros(T, N, N)
    for m = 1:N
        for n = 1:N
            out[n,m] = (-1)^(m+n) * det(in[[1:m-1; m+1:N],[1:n-1; n+1:N]])
        end
    end
    out /= det(in)
    return out
end

function transmat(N::Int)
    T = zeros(Float64, N+1, N+1)
    for n = 0:N
        for m = 0:N
            if n >= m
                T[m+1,n+1] = round(N/2,RoundNearestTiesAway)^(n-m) * binomial(n,m)
            end
        end
    end
    return T
end

end

# End of https://github.com/hassiweb/FractionalDelayFilter.jl

# TODO: fractional delay for streams
function fractional_delay(signal::AbstractArray, delay::Real; max_order::Int=7)
  order = FractionalDelayFilter.filtord(delay, maxorder=max_order)
  fractional_delay(signal, delay, order)
end

function fractional_delay(signal::AbstractArray, delay::Real, order::Int)
  (fdfcoef, nonzeroindex) = FractionalDelayFilter.getfdfcoef(order, delay)
  _fdfilter(signal, fdfcoef, nonzeroindex)
end

function _fdfilter(in::AbstractArray{T}, fdfcoef, nonzeroindex) where T
  T_base = T
  U = unit(T)
  if T <: Quantity
    T_base = ustrip(T)
  end

  out = zeros(T_base, length(in)+length(fdfcoef)-2+nonzeroindex)
  FractionalDelayFilter.fdfilter!(out, ustrip(in), fdfcoef, nonzeroindex)
  return out .* U
end

