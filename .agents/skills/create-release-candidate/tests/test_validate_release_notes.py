import unittest

from scripts.validate_release_notes import REQUIRED_LOCALES, validate


class ValidateReleaseNotesTests(unittest.TestCase):
    def document(self):
        return {
            "version": "5.0.1",
            "localizations": {
                locale: {"whatsNew": f"Notes for {locale}"}
                for locale in REQUIRED_LOCALES
            },
        }

    def test_accepts_exact_localized_document(self):
        result = validate(self.document(), "5.0.1")

        self.assertEqual(set(result), REQUIRED_LOCALES)

    def test_rejects_wrong_version(self):
        with self.assertRaisesRegex(ValueError, "Expected version"):
            validate(self.document(), "5.0.2")

    def test_rejects_missing_locale(self):
        document = self.document()
        del document["localizations"]["de-DE"]

        with self.assertRaisesRegex(ValueError, "Locale mismatch"):
            validate(document, "5.0.1")

    def test_rejects_empty_text(self):
        document = self.document()
        document["localizations"]["es-ES"]["whatsNew"] = "  "

        with self.assertRaisesRegex(ValueError, "must not be empty"):
            validate(document, "5.0.1")


if __name__ == "__main__":
    unittest.main()
