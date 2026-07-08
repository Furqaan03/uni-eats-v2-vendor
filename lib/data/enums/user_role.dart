enum UserRole {
  admin,
  staff,
  student,
  visitor,
  unknown,
}

/// ✅ Extension to handle conversion
extension UserRoleExtension on UserRole {
  static UserRole fromString(String? role) {
    switch (role?.toLowerCase()) {
      case 'admin':
        return UserRole.admin;
      case 'staff':
        return UserRole.staff;
      case 'student':
        return UserRole.student;
      case 'visitor':
        return UserRole.visitor;
      default:
        return UserRole.unknown;
    }
  }

  String get value {
    switch (this) {
      case UserRole.admin:
        return 'admin';
      case UserRole.staff:
        return 'staff';
      case UserRole.student:
        return 'student';
      case UserRole.visitor:
        return 'visitor';
      default:
        return 'unknown';
    }
  }
}
