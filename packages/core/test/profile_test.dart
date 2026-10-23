import 'package:kairos_core/kairos_core.dart';
import 'package:test/test.dart';

void main() {
  test('name and initials come from the trimmed first and last names', () {
    const profile = Profile(firstName: ' Asha ', lastName: 'rao');
    expect(profile.name, 'Asha rao');
    expect(profile.initials, 'AR');
    expect(const Profile(firstName: 'Ujjwal').initials, 'U');
    expect(const Profile().initials, isEmpty);
  });

  test('copyWith can sign out and remove the photo', () {
    const profile = Profile(email: 'a@gmail.com', photoPath: '/p.jpg');
    expect(profile.signedIn, isTrue);
    final cleared = profile.copyWith(clearEmail: true, clearPhoto: true);
    expect(cleared.signedIn, isFalse);
    expect(cleared.photoPath, isNull);
  });

  test('a Google name splits into first and last names', () {
    expect(
      const SignedInAccount(
        email: 'a@gmail.com',
        displayName: 'Ujjwal Kumar Jha',
      ).names,
      ('Ujjwal Kumar', 'Jha'),
    );
    expect(
      const SignedInAccount(email: 'a@gmail.com', displayName: 'Asha').names,
      ('Asha', ''),
    );
    expect(const SignedInAccount(email: 'a@gmail.com').names, ('', ''));
  });

  test('InMemoryProfileStore starts empty and keeps what is saved', () async {
    final store = InMemoryProfileStore();
    expect((await store.load()).onboarded, isFalse);
    await store.save(const Profile(firstName: 'A', onboarded: true));
    expect((await store.load()).firstName, 'A');
  });
}
