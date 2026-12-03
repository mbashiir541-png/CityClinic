import 'json.dart';

/// The logged-in patient's profile (`GET /patient/me`).
class Patient {
  const Patient({
    required this.id,
    required this.patientCode,
    required this.fullName,
    this.gender,
    this.dob,
    this.phone,
    this.address,
    this.email,
    this.loginPhone,
  });

  final int id;
  final String patientCode;
  final String fullName;
  final String? gender;

  /// `YYYY-MM-DD`, clinic calendar date.
  final String? dob;

  /// Contact phone on the patient record.
  final String? phone;
  final String? address;

  /// Login email (optional).
  final String? email;

  /// Login phone, normalised by the server (optional).
  final String? loginPhone;

  String get firstName => fullName.trim().split(RegExp(r'\s+')).first;

  factory Patient.fromJson(Map<String, dynamic> j) => Patient(
        id: asInt(j['id']),
        patientCode: j['patient_code'].toString(),
        fullName: j['full_name'].toString(),
        gender: asStringOrNull(j['gender']),
        dob: asStringOrNull(j['dob']),
        phone: asStringOrNull(j['phone']),
        address: asStringOrNull(j['address']),
        email: asStringOrNull(j['email']),
        loginPhone: asStringOrNull(j['login_phone']),
      );
}

/// Result of register / claim / login.
class AuthSession {
  const AuthSession({required this.token, required this.expiresAt, required this.patient});

  final String token;
  final String expiresAt;
  final Patient patient;

  factory AuthSession.fromJson(Map<String, dynamic> j) => AuthSession(
        token: j['token'].toString(),
        expiresAt: j['expires_at'].toString(),
        patient: Patient.fromJson(asMap(j['patient'])),
      );
}
