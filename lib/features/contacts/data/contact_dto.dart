import '../domain/contact.dart';

// Handwritten, immutable DTO with defensive JSON parsing and serialization.
// The domain entity uses Equatable; malformed optional fields remain harmless.
class ContactDto {
  ContactDto(Map<String, dynamic> json) : json = Map.unmodifiable(json);
  final Map<String, dynamic> json;

  int get id => (json['id'] as num).toInt();
  Map<String, dynamic> toJson() => Map.of(json);

  Contact toContact(String localId) {
    String read(Object? value) => value is String ? value.trim() : '';
    final address = json['address'] is Map ? json['address'] as Map : const {};
    final company = json['company'] is Map ? json['company'] as Map : const {};
    final details = <String, String>{
      'Username': read(json['username']),
      'Age': json['age'] is num ? '${json['age']}' : '',
      'Address': [
        address['address'],
        address['city'],
        address['state'],
        address['postalCode'],
        address['country'],
      ].map(read).where((part) => part.isNotEmpty).join(', '),
      'City': read(address['city']),
      'Company': read(company['name']),
      'Job title': read(company['title']),
      'Department': read(company['department']),
      'Website': read(json['website']),
    }..removeWhere((key, value) => value.isEmpty);
    return Contact(
      id: localId,
      remoteId: id,
      name: [
        read(json['firstName']),
        read(json['lastName']),
      ].where((part) => part.isNotEmpty).join(' '),
      email: read(json['email']),
      phone: read(json['phone']),
      avatar: read(json['image']),
      details: details,
    );
  }

  static Map<String, dynamic> mutationPayload(Contact contact) {
    final parts = contact.name.trim().split(RegExp(r'\s+'));
    return {
      'firstName': parts.first,
      'lastName': parts.skip(1).join(' '),
      'email': contact.email,
      'phone': contact.phone,
    };
  }
}

class ContactsPage {
  const ContactsPage(this.users, {required this.total, required this.skip});
  final List<ContactDto> users;
  final int total;
  final int skip;
}
