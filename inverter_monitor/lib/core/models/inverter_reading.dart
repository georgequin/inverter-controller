import 'package:equatable/equatable.dart';

double? _d(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString());
}

int? _i(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toInt();
  return int.tryParse(v.toString());
}

/// One live snapshot from the inverter (mirrors the backend InverterReading).
class InverterReading extends Equatable {
  const InverterReading({
    this.id,
    this.timestamp,
    this.gridVoltage,
    this.gridFrequency,
    this.outputVoltage,
    this.outputFrequency,
    this.outputApparentPower,
    this.outputActivePower,
    this.outputLoadPercent,
    this.busVoltage,
    this.batteryVoltage,
    this.batteryChargingCurrent,
    this.batteryCapacity,
    this.inverterHeatSinkTemp,
    this.pvInputCurrent,
    this.pvInputVoltage,
    this.pvInputPower,
    this.batteryDischargeCurrent,
    this.deviceStatus,
    this.mode,
    this.modeName,
    this.linkOk = true,
  });

  final int? id;
  final DateTime? timestamp;
  final double? gridVoltage;
  final double? gridFrequency;
  final double? outputVoltage;
  final double? outputFrequency;
  final int? outputApparentPower;
  final int? outputActivePower;
  final double? outputLoadPercent;
  final int? busVoltage;
  final double? batteryVoltage;
  final int? batteryChargingCurrent;
  final int? batteryCapacity;
  final int? inverterHeatSinkTemp;
  final double? pvInputCurrent;
  final double? pvInputVoltage;
  final double? pvInputPower;
  final int? batteryDischargeCurrent;
  final String? deviceStatus;
  final String? mode;
  final String? modeName;
  // False when the device was up and posting but couldn't read the
  // inverter over RS232 (QPIGS timeout/CRC failure). All the reading
  // fields above are null in that case.
  final bool linkOk;

  /// True when the grid appears connected (input voltage present).
  bool get gridConnected => linkOk && (gridVoltage ?? 0) > 50;

  /// True when a battery reading is present (voltage above noise floor).
  bool get batteryConnected => linkOk && (batteryVoltage ?? 0) > 5;

  /// True when solar is actively producing right now. A reading of 0 here
  /// doesn't prove no panel is wired - it's the same signal as "no sun
  /// right now" - so this answers "producing," not "physically present."
  bool get pvProducing => linkOk && (pvInputPower ?? 0) > 0;

  /// How long ago this reading was posted, or null if there's no timestamp.
  Duration? ageFrom(DateTime now) => timestamp == null ? null : now.difference(timestamp!);

  factory InverterReading.fromJson(Map<String, dynamic> j) {
    return InverterReading(
      id: _i(j['id']),
      timestamp: j['timestamp'] != null ? DateTime.tryParse(j['timestamp'].toString()) : null,
      gridVoltage: _d(j['gridVoltage']),
      gridFrequency: _d(j['gridFrequency']),
      outputVoltage: _d(j['outputVoltage']),
      outputFrequency: _d(j['outputFrequency']),
      outputApparentPower: _i(j['outputApparentPower']),
      outputActivePower: _i(j['outputActivePower']),
      outputLoadPercent: _d(j['outputLoadPercent']),
      busVoltage: _i(j['busVoltage']),
      batteryVoltage: _d(j['batteryVoltage']),
      batteryChargingCurrent: _i(j['batteryChargingCurrent']),
      batteryCapacity: _i(j['batteryCapacity']),
      inverterHeatSinkTemp: _i(j['inverterHeatSinkTemp']),
      pvInputCurrent: _d(j['pvInputCurrent']),
      pvInputVoltage: _d(j['pvInputVoltage']),
      pvInputPower: _d(j['pvInputPower']),
      batteryDischargeCurrent: _i(j['batteryDischargeCurrent']),
      deviceStatus: j['deviceStatus']?.toString(),
      mode: j['mode']?.toString(),
      modeName: j['modeName']?.toString(),
      linkOk: j['linkOk'] is bool ? j['linkOk'] as bool : true,
    );
  }

  @override
  List<Object?> get props => [
        id, timestamp, gridVoltage, gridFrequency, outputVoltage, outputFrequency,
        outputApparentPower, outputActivePower, outputLoadPercent, busVoltage,
        batteryVoltage, batteryChargingCurrent, batteryCapacity, inverterHeatSinkTemp,
        pvInputCurrent, pvInputVoltage, pvInputPower, batteryDischargeCurrent,
        deviceStatus, mode, modeName, linkOk,
      ];
}
