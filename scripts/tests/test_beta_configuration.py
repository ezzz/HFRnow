"""Tests for the internal-TestFlight beta variant (LOT-161 step 1, #251).

The beta must get its own bundle id and display name from App/Config/Beta.xcconfig while Debug and Release keep
hfrplus.red.super: a target-level setting in project.pbxproj would silently win over the xcconfig, so these tests read
the project file itself.
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
PROJECT = ROOT / "App/SwiftHFR.xcodeproj/project.pbxproj"
SCHEMES = ROOT / "App/SwiftHFR.xcodeproj/xcshareddata/xcschemes"
BETA_XCCONFIG = ROOT / "App/Config/Beta.xcconfig"
APP_TARGET_LIST = "Build configuration list for PBXNativeTarget \"SwiftHFR\""


def configurations(project: str, list_name: str) -> dict[str, str]:
    """Maps each configuration name of a configuration list to the text of its XCBuildConfiguration block."""
    listed = re.search(r"/\* " + re.escape(list_name) + r" \*/ = \{.*?buildConfigurations = \((.*?)\);", project, re.S)
    assert listed, list_name
    result = {}
    for ident, name in re.findall(r"([0-9A-F]{24}) /\* (\w+) \*/", listed.group(1)):
        block = re.search(r"\t\t" + ident + r" /\* \w+ \*/ = \{\n(.*?)\n\t\t\};", project, re.S)
        assert block, ident
        result[name] = block.group(1)
    return result


def xcconfig_value(text: str, key: str) -> str | None:
    match = re.search(r"^" + re.escape(key) + r"\s*=\s*(.*?)\s*$", text, re.M)
    return match.group(1) if match else None


class BetaConfigurationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.project = PROJECT.read_text(encoding="utf-8")

    def test_every_list_has_a_beta_configuration(self):
        for name in ("Build configuration list for PBXProject \"SwiftHFR\"", APP_TARGET_LIST,
                     "Build configuration list for PBXNativeTarget \"SwiftHFRTests\""):
            self.assertEqual(sorted(configurations(self.project, name)), ["Beta", "Debug", "Release"], name)

    def test_debug_and_release_keep_the_store_bundle_id(self):
        app = configurations(self.project, APP_TARGET_LIST)
        for name in ("Debug", "Release"):
            self.assertIn("PRODUCT_BUNDLE_IDENTIFIER = hfrplus.red.super;", app[name], name)
            self.assertIn("INFOPLIST_KEY_CFBundleDisplayName = HFR;", app[name], name)
            self.assertIn("/* Shared.xcconfig */", app[name], name)

    def test_beta_takes_its_identity_from_the_xcconfig(self):
        beta = configurations(self.project, APP_TARGET_LIST)["Beta"]
        self.assertIn("baseConfigurationReference = 080A00000000000000000504 /* Beta.xcconfig */;", beta)
        # A target-level value would override the xcconfig and ship the beta under the store id.
        self.assertNotIn("PRODUCT_BUNDLE_IDENTIFIER", beta)
        self.assertNotIn("CFBundleDisplayName", beta)
        self.assertIn("path = Config/Beta.xcconfig;", self.project)
        text = BETA_XCCONFIG.read_text(encoding="utf-8")
        self.assertIn('#include "Shared.xcconfig"', text)
        self.assertEqual(xcconfig_value(text, "PRODUCT_BUNDLE_IDENTIFIER"), "hfrplus-swift.red.super")
        self.assertEqual(xcconfig_value(text, "INFOPLIST_KEY_CFBundleDisplayName"), "SwiftHFR β")
        self.assertEqual(xcconfig_value(text, "DEVELOPMENT_TEAM"), "QMG83DG7YP")
        self.assertEqual(xcconfig_value(text, "CODE_SIGN_STYLE"), "Automatic")

    def test_beta_build_settings_otherwise_match_release(self):
        app = configurations(self.project, APP_TARGET_LIST)
        dropped = ("PRODUCT_BUNDLE_IDENTIFIER", "INFOPLIST_KEY_CFBundleDisplayName", "baseConfigurationReference", "name =")

        def settings(block: str) -> list[str]:
            return [line for line in block.splitlines()[1:] if not any(key in line for key in dropped)]

        self.assertEqual(settings(app["Beta"]), settings(app["Release"]))

    def test_beta_scheme_archives_the_beta_configuration(self):
        scheme = (SCHEMES / "SwiftHFR Beta.xcscheme").read_text(encoding="utf-8")
        for action in ("LaunchAction", "ProfileAction", "ArchiveAction"):
            self.assertRegex(scheme, r"<" + action + r"\s+buildConfiguration = \"Beta\"", action)
        default = (SCHEMES / "SwiftHFR.xcscheme").read_text(encoding="utf-8")
        self.assertRegex(default, r"<ArchiveAction\s+buildConfiguration = \"Release\"")


if __name__ == "__main__":
    unittest.main()
