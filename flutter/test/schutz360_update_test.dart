import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_hbb/common/widgets/schutz360_update.dart';

void main() {
  test('compares numeric version components and rejects invalid tags', () {
    expect(schutz360IsNewer('v1.1.0', 'v1.10.0'), isTrue);
    expect(schutz360IsNewer('v1.2.0', 'v1.1.9'), isFalse);
    expect(schutz360IsNewer('v1.2.0', 'v1.2.0'), isFalse);
    expect(schutz360IsNewer('v1.2.0', 'v1.3.0-beta'), isFalse);
    expect(schutz360IsNewer('development', 'v1.3.0'), isFalse);
    expect(schutz360VersionParts('v1.3.0/evil'), isNull);
  });
  test('rejects drafts, pre-releases and noncanonical URLs', () {
    final release = <String, dynamic>{
      'tag_name': 'v1.3.0',
      'html_url': 'https://github.com/MerodicemDE/Schutz360-Support/releases/tag/v1.3.0',
      'draft': false, 'prerelease': false,
    };
    expect(schutz360ReadLatestTag(release, 'v1.2.0'), 'v1.3.0');
    expect(schutz360ReadLatestTag({...release, 'draft': true}, 'v1.2.0'), isNull);
    expect(schutz360ReadLatestTag({...release, 'prerelease': true}, 'v1.2.0'), isNull);
    expect(schutz360ReadLatestTag({...release, 'html_url': 'https://example.com'}, 'v1.2.0'), isNull);
  });
}
