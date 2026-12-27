import unittest

from release_metadata import release_metadata


class ReleaseMetadataTest(unittest.TestCase):
    def test_stable_version(self):
        self.assertEqual(
            release_metadata("name: email_friend\nversion: 1.2.3+42\n", "v1.2.3"),
            {"tag": "v1.2.3", "version_name": "1.2.3", "version_code": "42"},
        )

    def test_prerelease_and_yaml_comment(self):
        self.assertEqual(
            release_metadata("version: '2.0.0-rc.1+43' # next\n", "v2.0.0-rc.1")
            ["version_name"],
            "2.0.0-rc.1",
        )

    def test_reject_invalid_versions(self):
        for version in (
            "1.0.0", "1.0.0+0", "1.0.0+-1", "1.0.0+01", "1.0.0+2100000001",
            "01.0.0+1", "1.0+1", "1.0.0-rc.01+1", "1.0.0-+1",
        ):
            with self.subTest(version=version), self.assertRaises(ValueError):
                release_metadata(f"version: {version}\n", "v1.0.0")

    def test_reject_missing_or_duplicate_version(self):
        for pubspec in ("name: app\n", "  version: 1.0.0+1\n",
                        "version: 1.0.0+1\nversion: 1.0.0+1\n"):
            with self.subTest(pubspec=pubspec), self.assertRaises(ValueError):
                release_metadata(pubspec, "v1.0.0")

    def test_reject_mismatched_or_unsafe_tag(self):
        for tag in ("v1.0.1", "1.0.0", "v1.0.0+1", "v1.0.0\nextra=value",
                    "v1.0.0;echo bad", "refs/heads/main"):
            with self.subTest(tag=tag), self.assertRaises(ValueError):
                release_metadata("version: 1.0.0+1\n", tag)

    def test_android_version_code_upper_bound(self):
        self.assertEqual(
            release_metadata("version: 1.0.0+2100000000\n", "v1.0.0")
            ["version_code"],
            "2100000000",
        )


if __name__ == "__main__":
    unittest.main()
