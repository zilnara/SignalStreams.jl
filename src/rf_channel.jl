
# define a randomized RF channel simulation for testing
# this is a fairly arbitrary channel and should not be taken as a realistic simulation
# of any particular physical scenario. It's just meant to test out the various impairments
# and code for managing chains of impairments.
struct RfTestChannel
  channel_fc :: Frequency
  channel_fs :: Frequency

  tx_dc_offset :: Number
  tx_iq_skew :: Real

  tx_freq_err :: Frequency
  tx_fc_phase :: Angle
  tx_to_channel_rate :: Real

  delay :: Time
  channel_impulse_response :: Union{DSP.FilterCoefficients, Nothing}

  total_gain_tx_to_rx :: Gain

  rx_noise_power :: Power

  rx_dc_offset :: Number
  rx_iq_skew :: Real

  rx_freq_err :: Frequency
  rx_fc_phase :: Angle
  rx_to_channel_rate :: Real
end

function RfTestChannel(
    fc::Frequency, fs::Frequency, range::Length,

    channel_fc::Frequency=fc, channel_fs::Frequency=2fs,

    tx_dc_offset_db::Real=-30, tx_iq_skew_db::Real=-30,
    tx_freq_error_ppm::Real=1,

    max_delay::Time = 100u"ms",

    delay_spread::Time = 99u"ns",

    tx_gain::Gain = 0u"dB",
    path_loss::Gain = uconvertrp(u"dB", 4pi * fc * range / u"c" |> NoUnits),
    rician_fading_k::Real = rand(Exponential(0.25)), rician_fading_omega::Real=1,
    rx_gain::Gain = 0u"dB",

    rx_noise_temperature::Quantity = 25u"°C",

    rx_dc_offset_db::Real=-30, rx_iq_skew_db::Real=-30,
    rx_freq_error_ppm::Real=1,
  )

  tx_dc_offset = randn(ComplexF64) * db2amp(tx_dc_offset_db)
  tx_iq_skew = randn(Float64) * db2amp(tx_iq_skew_db)

  tx_freq_err_factor = randn(Float64) * 1e-6 * tx_freq_error_ppm
  tx_freq_err = fc * tx_freq_err_factor
  tx_fc_phase = rand(Uniform(-1, 1)) * hc

  tx_fs = fs * (1 + tx_freq_err_factor)
  tx_to_channel_rate = ustrip(NoUnits, fs / tx_fs)

  delay = rand(Uniform(0, 1)) * max_delay

  channel_impulse_response = multipath_fading_filter(STAIRWELL_FADING_MODEL, range, channel_fs, delay_spread)

  K = rician_fading_k
  sigma = sqrt(rician_fading_omega / (2 * (1 + K))); nu = sigma * sqrt(2K)
  fading_gain = uconvertrp(u"dB", rand(Rician(nu, sigma)))

  total_gain_tx_to_rx = tx_gain * rx_gain * fading_gain / path_loss

  rx_noise_power = Unitful.k * channel_fs * (rx_noise_temperature |> u"K") |> u"dBm"

  rx_dc_offset = randn(ComplexF64) * db2amp(rx_dc_offset_db)
  rx_iq_skew = randn(Float64) * db2amp(rx_iq_skew_db)

  rx_freq_err_factor = randn(Float64) * 1e-6 * rx_freq_error_ppm
  rx_freq_err = fc * rx_freq_err_factor
  rx_fc_phase = rand(Uniform(-1, 1)) * hc

  rx_fs = fs * (1 + rx_freq_err_factor)
  rx_to_channel_rate = ustrip(NoUnits, fs / rx_fs)

  RfTestChannel(
    channel_fc, channel_fs,
    tx_dc_offset, tx_iq_skew,
    tx_freq_err, tx_fc_phase, tx_to_channel_rate,
    delay,
    channel_impulse_response,
    total_gain_tx_to_rx,
    rx_noise_power,
    rx_dc_offset,
    rx_iq_skew,
    rx_freq_err,
    rx_fc_phase,
    rx_to_channel_rate,
  )
end

function rf_test_channel_impairments(ch :: RfTestChannel)
  impairments = ChannelImpairment[]

  if (!iszero([ch.tx_dc_offset, ch.tx_iq_skew]))
    a = 1; b = (im - ch.tx_iq_skew) / hypot(1, ch.tx_iq_skew)

    push!(impairments, QuadratureError(ch.tx_dc_offset, a, b))
  end

  if ch.tx_to_channel_rate > 1
    push!(impairments, Resample(ch.tx_to_channel_rate))
  end

  if (!iszero([ch.tx_freq_err, ch.tx_fc_phase]))
    push!(impairments, CFO(ch.tx_freq_err, ch.tx_fc_phase))
  end

  # TODO: optimize; several of these things in a row can be combined into the channel impulse response to be implemented with just one convolution:
    # resampling filter(s)
    # fractional part of delay
    # channel impulse response
    # phase shift, if not already handled by a frequency shift
    # path gain/loss
  if ch.tx_to_channel_rate < 1
    push!(impairments, Resample(ch.tx_to_channel_rate))
  end

  if !isnothing(ch.channel_impulse_response)
    push!(impairments, ImpulseResponse(ch.channel_impulse_response))
  end

  gain = uconvertrp(NoUnits, ch.total_gain_tx_to_rx)
  push!(impairments, ImpulseResponse([gain]))

  if !iszero(ch.delay)
    push!(impairments, TimeShift(ch.delay))
  end

  if !iszero(ch.total_gain_tx_to_rx)
    push!(impairments, AmplitudeGain(uconvertrp(NoUnits, ch.total_gain_tx_to_rx)))
  end

  if !iszero(ch.rx_noise_power)
    push!(impairments, AWGN(ch.rx_noise_power))
  end

  if (!iszero([ch.rx_freq_err, ch.rx_fc_phase]))
    push!(impairments, CFO(-ch.rx_freq_err, -ch.rx_fc_phase))
  end

  if ch.rx_to_channel_rate > 1
    push!(impairments, Resample(inv(ch.rx_to_channel_rate)))
  end

  if (!iszero([ch.rx_dc_offset, ch.rx_iq_skew]))
    a = 1; b = (im - ch.rx_iq_skew) / hypot(1, ch.rx_iq_skew)

    push!(impairments, QuadratureError(ch.rx_dc_offset, a, b))
  end

  impairments
end

