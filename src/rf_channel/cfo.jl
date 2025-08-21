
# TODO: time varying error
# TODO: sample rate error

struct CFO <: ChannelImpairment
  freq_err :: Frequency
  phase_err :: Angle

  CFO(freq_err::Frequency, phase_err::Angle=0hc) = new(freq_err, phase_err)
end

impair!(x::SignalArray, cfo::CFO) = freq_shift!(x, cfo.freq_err, cfo.phase_err)
impair!(x::SignalStream, cfo::CFO) = freq_shift!(x, cfo.freq_err, cfo.phase_err)

repair!(x, cfo::CFO) = impair!(x, CFO(-cfo.freq_err, -cfo.phase_err))

