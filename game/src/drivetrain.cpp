#include "liberty/game/drivetrain.hpp"

#include <algorithm>
#include <cmath>
#include <cstddef>

namespace liberty::game {

namespace {

constexpr int kFirstGear = 1;
constexpr int kGearCount = 6;
constexpr int kLastGear = kGearCount;

constexpr float kPi = 3.14159265358979323846f;

// Curva de par normalizada: ralentí -> 0.55, par máximo -> 1.0, corte -> 0.75.
constexpr float kIdleTorqueFactor = 0.55f;
constexpr float kPeakTorqueFactor = 1.0f;
constexpr float kLimitTorqueFactor = 0.75f;

// Umbrales de la caja automática que no dependen de la configuración.
constexpr float kMinUpshiftThrottle = 0.1f;
constexpr float kMinDownshiftSpeed = 0.5f;

float rpm_lower_bound(const VehicleConfig& config) {
  return std::min(config.idle_rpm, config.max_rpm);
}

float rpm_upper_bound(const VehicleConfig& config) {
  return std::max(config.idle_rpm, config.max_rpm);
}

/// Régimen del motor para una marcha y una velocidad dadas [rpm], limitado al
/// rango de trabajo del motor.
float compute_rpm(const VehicleConfig& config, int gear, float speed) {
  const float lower = rpm_lower_bound(config);
  const float upper = rpm_upper_bound(config);
  if (config.wheel_radius <= 0.0f) {
    return lower;
  }

  const int index = std::clamp(gear, kFirstGear, kLastGear) - 1;
  const float ratio = config.gear_ratios[static_cast<std::size_t>(index)];

  const float wheel_omega = std::abs(speed) / config.wheel_radius;  // rad/s
  const float raw_rpm =
      wheel_omega * ratio * config.final_drive * 60.0f / (2.0f * kPi);
  return std::clamp(raw_rpm, lower, upper);
}

/// Factor de par [0,1] de la curva normalizada, interpolado a tramos lineales.
float torque_factor(const VehicleConfig& config, float rpm) {
  const float idle = config.idle_rpm;
  const float peak = config.peak_torque_rpm;
  const float limit = std::max(config.max_rpm, peak);

  if (rpm <= peak) {
    const float span = peak - idle;
    if (span <= 0.0f) {
      return kPeakTorqueFactor;
    }
    const float t = std::clamp((rpm - idle) / span, 0.0f, 1.0f);
    return kIdleTorqueFactor + t * (kPeakTorqueFactor - kIdleTorqueFactor);
  }

  const float span = limit - peak;
  if (span <= 0.0f) {
    return kLimitTorqueFactor;
  }
  const float t = std::clamp((rpm - peak) / span, 0.0f, 1.0f);
  return kPeakTorqueFactor + t * (kLimitTorqueFactor - kPeakTorqueFactor);
}

/// Par en el eje motriz para una marcha, régimen y acelerador dados [Nm].
float compute_wheel_torque(const VehicleConfig& config, int gear, float rpm,
                           float throttle) {
  const int index = std::clamp(gear, kFirstGear, kLastGear) - 1;
  const float ratio = config.gear_ratios[static_cast<std::size_t>(index)];

  const float motor_torque =
      config.peak_torque * torque_factor(config, rpm) * throttle;
  return motor_torque * ratio * config.final_drive * config.drive_efficiency;
}

}  // namespace

Drivetrain::Drivetrain(const VehicleConfig& config) : config_(config) {
  reset();
}

float Drivetrain::update(float throttle, float speed, float dt) {
  const float throttle_clamped = std::clamp(throttle, 0.0f, 1.0f);
  const float abs_speed = std::abs(speed);

  rpm_ = compute_rpm(config_, gear_, speed);

  // Caja automática: solo decide cuando no hay un cambio en curso.
  if (shift_timer_ <= 0.0f) {
    if (rpm_ > config_.upshift_rpm && gear_ < kLastGear &&
        throttle_clamped > kMinUpshiftThrottle) {
      ++gear_;
      shift_timer_ = std::max(config_.shift_time, 0.0f);
      rpm_ = compute_rpm(config_, gear_, speed);
    } else if (rpm_ < config_.downshift_rpm && gear_ > kFirstGear &&
               abs_speed > kMinDownshiftSpeed) {
      --gear_;
      shift_timer_ = std::max(config_.shift_time, 0.0f);
      rpm_ = compute_rpm(config_, gear_, speed);
    } else if (gear_ > kFirstGear && abs_speed <= kMinDownshiftSpeed) {
      // Detenido (frenada a fondo o choque) en una marcha alta: la caja
      // vuelve a primera para arrancar con par, sin pasar por cada marcha.
      gear_ = kFirstGear;
      shift_timer_ = std::max(config_.shift_time, 0.0f);
      rpm_ = compute_rpm(config_, gear_, speed);
    }
  }

  // Durante el cambio no se transmite par.
  if (shift_timer_ > 0.0f) {
    wheel_torque_ = 0.0f;
    if (dt > 0.0f) {
      shift_timer_ = std::max(shift_timer_ - dt, 0.0f);
    }
    return wheel_torque_;
  }

  // Limitador de régimen: en el corte el motor no entrega par. Evita que el
  // patinaje de las ruedas motrices acelere el cigüeñal sin límite.
  if (rpm_ >= rpm_upper_bound(config_) - 1.0f) {
    wheel_torque_ = 0.0f;
    return wheel_torque_;
  }

  wheel_torque_ =
      compute_wheel_torque(config_, gear_, rpm_, throttle_clamped);
  return wheel_torque_;
}

void Drivetrain::reset() {
  gear_ = kFirstGear;
  rpm_ = compute_rpm(config_, gear_, 0.0f);
  wheel_torque_ = 0.0f;
  shift_timer_ = 0.0f;
}

int Drivetrain::gear() const { return gear_; }

float Drivetrain::rpm() const { return rpm_; }

float Drivetrain::wheel_torque() const { return wheel_torque_; }

bool Drivetrain::shifting() const { return shift_timer_ > 0.0f; }

}  // namespace liberty::game
