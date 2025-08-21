# Some useful stuff for the REPL.
# Throw whatever you want in here, activate it with `include("prelude.jl);`

using AbstractFFTs
# using AxisArrays
using Distributions
using DSP
# using MetaArrays
import Multirate
using Plots
#import SignalAnalysis

using Unitful
import Unitful: Frequency, Hz, kHz, MHz, GHz
import Unitful: Time, s, ms, μs, ns
import Unitful: Power, W, mW, dBm
import Unitful: Length, m, km
import Unitful: ElectricalResistance as Impedance, Ω, Z0
import Unitful: Voltage, V, mV
import Unitful: dB
import Unitful: rad

usec = μs
ohm = Ω

;
