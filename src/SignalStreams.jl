module SignalStreams

using AbstractFFTs
using AxisArrays
using Distributions
using DSP
using MetaArrays
using RecipesBase

import Mmap
import Multirate
import Random

using Unitful
import Unitful: Frequency, Power, Time
import Unitful: ElectricalResistance as Impedance, Ω, Z0
import Unitful: Hz, mW, dBm, s
import Unitful: Length, m, km
import Unitful: ElectricalResistance as Impedance, Ω, Z0
import Unitful: Voltage, V, mV

# AxisArray doesn't have custom broadcasting, so we add some
include("axis_array/broadcasting.jl");

include("util/gray_code.jl");
include("util/units.jl");

include("stream.jl");
include("stream/async.jl");
include("stream/sync.jl");
include("stream/convert.jl");
include("stream/map.jl");
include("stream/realign.jl");

include("signal/metadata.jl");

include("signal_array.jl");
include("signal_array/broadcast.jl");
include("signal_array/map.jl");
include("signal_array/file_io.jl");
include("signal_array/plot.jl");
include("signal_array/views.jl");

include("signal_stream.jl");
include("signal_stream/convert.jl");
include("signal_stream/map.jl");

include("signal/convert.jl");
include("signal/channelize.jl");
include("signal/convolution.jl");
include("signal/cw.jl");
include("signal/filt.jl");
include("signal/frac_delay.jl");
include("signal/freq_shift.jl");
include("signal/impulse.jl");
include("signal/measurement.jl");
include("signal/modulation.jl");
include("signal/noise.jl");
include("signal/resample.jl");
include("signal/sweep.jl");

include("distributions/nakagami.jl");

include("rf_channel/impairment.jl");
include("rf_channel/cfo.jl");
include("rf_channel/impulse_response.jl");
include("rf_channel/gain.jl");
include("rf_channel/multipath.jl");
include("rf_channel/noise.jl");
include("rf_channel/quadrature_error.jl");
include("rf_channel/resample.jl");
include("rf_channel/time_shift.jl");
include("rf_channel.jl");

include("spectrum/waterfall.jl");

end # module SignalStreams

