import '../../../core/constants/grade_level.dart';
import '../../../core/constants/academic_stream.dart';

/// Data Transfer Object for a new user registration request.
/// Passed from the UI layer to [AuthService.register].
class RegisterRequest {
  final String name;
  final String email;
  final String password;
  final GradeLevel? gradeLevel;
  final AcademicStream? stream;

  const RegisterRequest({
    required this.name,
    required this.email,
    required this.password,
    this.gradeLevel,
    this.stream,
  });

  Map<String, dynamic> toJson() => {
    'name': name,
    'email': email,
    'password': password,
    if (gradeLevel != null) 'gradeLevel': gradeLevel!.numericValue,
    if (stream != null) 'stream': stream!.name.toUpperCase(),
  };

  @override
  String toString() =>
      'RegisterRequest(name: $name, email: $email, grade: $gradeLevel)';
}
