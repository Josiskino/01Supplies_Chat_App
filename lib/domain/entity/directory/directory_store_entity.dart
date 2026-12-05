/// A partner store, with what the directory needs to reach its owner.
class DirectoryStoreEntity {
  const DirectoryStoreEntity({
    required this.id,
    required this.name,
    this.ownerId,
    this.ownerName,
    this.ownerEmail,
    this.ownerAvatarUrl,
    this.ownerPhones = const [],
    this.contactPhones = const [],
    this.contactEmail,
    this.logoUrl,
  });

  final String id;
  final String name;

  /// Vendor account owning the store. Absent when the API hides it from the
  /// caller (no `stores.read.any`) or the owner lookup timed out.
  final String? ownerId;
  final String? ownerName;
  final String? ownerEmail;
  final String? ownerAvatarUrl;
  final List<String> ownerPhones;
  final List<String> contactPhones;
  final String? contactEmail;
  final String? logoUrl;
}
