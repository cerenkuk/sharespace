class UserProfile {
  final String id, email, fullName;
  final String? phone, bio, photoUrl;
  final List<String> roles;
  final bool googleLinked;
  const UserProfile(
      {required this.id,
      required this.email,
      required this.fullName,
      this.phone,
      this.bio,
      this.photoUrl,
      this.roles = const [],
      this.googleLinked = false});
  factory UserProfile.fromJson(Map<String, dynamic> j) => UserProfile(
      id: j['id'],
      email: j['email'],
      fullName: j['fullName'] ?? '',
      phone: j['phone'],
      bio: j['bio'],
      photoUrl: j['photoUrl'],
      roles: List<String>.from(j['roles'] ?? []),
      googleLinked: j['googleLinked'] == true);
}
