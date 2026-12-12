#!/usr/bin/env python3
"""Generate BloxLauncher.xcodeproj/project.pbxproj.

Why a script, not a hand-written file: a pbxproj is a web of
cross-referenced 24-hex UUIDs — every build file, file
reference, group, target and build phase points at the others
by UUID. Generating them from one table of files keeps the
references consistent; hand-editing one invites a dangling
UUID that only shows up when Xcode opens the project.

The script is deterministic (uuid5 from the file path), so
re-running it produces the same project file.

Usage: python3 generate-pbxproj.py
Output: ../BloxLauncher.xcodeproj/project.pbxproj
"""
import hashlib
import os
import uuid

ROOT = os.path.dirname(os.path.abspath(__file__))
PROJECT_DIR = os.path.join(ROOT, "BloxLauncher")
OUT = os.path.join(ROOT, "BloxLauncher.xcodeproj", "project.pbxproj")

# (path relative to BloxLauncher/, build phase)
# Sources go in Sources; PrivacyPolicy.txt is a resource (it is
# shown in-app by SettingsView); the asset catalog is a resource.
SOURCES = [
    "BloxLauncherApp.swift",
    "BloxTheme.swift",
    "Config.swift",
    "Models.swift",
    "LauncherModel.swift",
    "Services/FirebaseAuthService.swift",
    "Services/KeychainService.swift",
    "Services/SessionStore.swift",
    "Services/BloxStore.swift",
    "Services/LocalWebServer.swift",
    "Services/GoogleSignInService.swift",
    "Views/GoogleAuthWebView.swift",
    "Views/ContentView.swift",
    "Views/LoginView.swift",
    "Views/LibraryView.swift",
    "Views/GameView.swift",
    "Views/SettingsView.swift",
]
RESOURCES = [
    "PrivacyPolicy.txt",
    "Assets.xcassets",
]


def uid(name: str) -> str:
    """A stable 24-hex UUID for a name (Xcode uses 24 hex chars)."""
    return uuid.uuid5(uuid.NAMESPACE_URL, "blox-launcher:" + name).hex.upper()[:24]


def main() -> None:
    files = SOURCES + RESOURCES
    # Every file that exists must be listed; every listed file
    # must exist — fail loudly instead of emitting a project
    # that references a missing file.
    for rel in files:
        path = os.path.join(PROJECT_DIR, rel)
        assert os.path.exists(path), f"missing file: {path}"

    pbx = {
        "root": uid("PBXProject"),
        "target": uid("PBXNativeTarget:BloxLauncher"),
        "product": uid("PBXFileReference:BloxLauncher.app"),
        "mainGroup": uid("PBXGroup:main"),
        "appGroup": uid("PBXGroup:BloxLauncher"),
        "servicesGroup": uid("PBXGroup:Services"),
        "viewsGroup": uid("PBXGroup:Views"),
        "productsGroup": uid("PBXGroup:Products"),
        "sourcesPhase": uid("PBXSourcesBuildPhase"),
        "resourcesPhase": uid("PBXResourcesBuildPhase"),
        "frameworksPhase": uid("PBXFrameworksBuildPhase"),
        "configList": uid("XCConfigurationList:project"),
        "targetConfigList": uid("XCConfigurationList:target"),
        "debugProject": uid("XCBuildConfiguration:project:Debug"),
        "releaseProject": uid("XCBuildConfiguration:project:Release"),
        "debugTarget": uid("XCBuildConfiguration:target:Debug"),
        "releaseTarget": uid("XCBuildConfiguration:target:Release"),
        "infoPlist": uid("PBXFileReference:Info.plist"),
        "entitlements": None,  # no entitlements file: no special capabilities
    }

    def fileref(rel: str) -> str:
        return uid("PBXFileReference:" + rel)

    def buildfile(rel: str) -> str:
        return uid("PBXBuildFile:" + rel)

    lines = []
    w = lines.append

    w("// !$*UTF8*$!")
    w("{")
    w("\tarchiveVersion = 1;")
    w("\tclasses = {")
    w("\t};")
    w("\tobjectVersion = 56;")
    w("\tobjects = {")
    w("")

    # ---- PBXBuildFile ----
    w("\t/* Begin PBXBuildFile section */")
    for rel in files:
        phase = "Sources" if rel in SOURCES else "Resources"
        w(f"\t\t{buildfile(rel)} /* {os.path.basename(rel)} in {phase} */ = {{isa = PBXBuildFile; fileRef = {fileref(rel)} /* {os.path.basename(rel)} */; }};")
    w("\t/* End PBXBuildFile section */")
    w("")

    # ---- PBXFileReference ----
    w("\t/* Begin PBXFileReference section */")
    for rel in files:
        if rel.endswith(".swift"):
            ftype, enc = "sourcecode.swift", ""
        elif rel.endswith(".txt"):
            ftype, enc = "text", ""
        elif rel == "Assets.xcassets":
            ftype, enc = "folder.assetcatalog", ""
        else:
            ftype, enc = "text", ""
        w(f"\t\t{fileref(rel)} /* {os.path.basename(rel)} */ = {{isa = PBXFileReference; lastKnownFileType = {ftype}; path = {rel}; sourceTree = \"<group>\"; }};")
    w(f"\t\t{pbx['infoPlist']} /* Info.plist */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = Info.plist; sourceTree = \"<group>\"; }};")
    w(f"\t\t{pbx['product']} /* BloxLauncher.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = BloxLauncher.app; sourceTree = BUILT_PRODUCTS_DIR; }};")
    w("\t/* End PBXFileReference section */")
    w("")

    # ---- PBXFrameworksBuildPhase ----
    w("\t/* Begin PBXFrameworksBuildPhase section */")
    w(f"\t\t{pbx['frameworksPhase']} /* Frameworks */ = {{")
    w("\t\t\tisa = PBXFrameworksBuildPhase;")
    w("\t\t\tbuildActionMask = 2147483647;")
    w("\t\t\tfiles = (")
    w("\t\t\t);")
    w("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
    w("\t\t};")
    w("\t/* End PBXFrameworksBuildPhase section */")
    w("")

    # ---- PBXGroup ----
    w("\t/* Begin PBXGroup section */")
    app_children = ",\n".join(f"\t\t\t\t{fileref(rel)} /* {os.path.basename(rel)} */" for rel in
                              ["BloxLauncherApp.swift", "BloxTheme.swift", "Config.swift", "Models.swift",
                               "LauncherModel.swift", "Info.plist", "PrivacyPolicy.txt", "Assets.xcassets"])
    w(f"\t\t{pbx['appGroup']} /* BloxLauncher */ = {{")
    w("\t\t\tisa = PBXGroup;")
    w("\t\t\tchildren = (")
    w(app_children + ",")
    w(f"\t\t\t\t{pbx['servicesGroup']} /* Services */,")
    w(f"\t\t\t\t{pbx['viewsGroup']} /* Views */,")
    w("\t\t\t);")
    w("\t\t\tpath = BloxLauncher;")
    w("\t\t\tsourceTree = \"<group>\";")
    w("\t\t};")
    services_children = ",\n".join(f"\t\t\t\t{fileref('Services/' + f)} /* {f} */" for f in
                                   ["FirebaseAuthService.swift", "KeychainService.swift", "SessionStore.swift",
                                    "BloxStore.swift", "LocalWebServer.swift", "GoogleSignInService.swift"])
    w(f"\t\t{pbx['servicesGroup']} /* Services */ = {{")
    w("\t\t\tisa = PBXGroup;")
    w("\t\t\tchildren = (")
    w(services_children + ",")
    w("\t\t\t);")
    w("\t\t\tpath = Services;")
    w("\t\t\tsourceTree = \"<group>\";")
    w("\t\t};")
    views_children = ",\n".join(f"\t\t\t\t{fileref('Views/' + f)} /* {f} */" for f in
                                ["GoogleAuthWebView.swift", "ContentView.swift", "LoginView.swift",
                                 "LibraryView.swift", "GameView.swift", "SettingsView.swift"])
    w(f"\t\t{pbx['viewsGroup']} /* Views */ = {{")
    w("\t\t\tisa = PBXGroup;")
    w("\t\t\tchildren = (")
    w(views_children + ",")
    w("\t\t\t);")
    w("\t\t\tpath = Views;")
    w("\t\t\tsourceTree = \"<group>\";")
    w("\t\t};")
    w(f"\t\t{pbx['mainGroup']} = {{")
    w("\t\t\tisa = PBXGroup;")
    w("\t\t\tchildren = (")
    w(f"\t\t\t\t{pbx['appGroup']} /* BloxLauncher */,")
    w(f"\t\t\t\t{pbx['productsGroup']} /* Products */,")
    w("\t\t\t);")
    w("\t\t\tsourceTree = \"<group>\";")
    w("\t\t};")
    w(f"\t\t{pbx['productsGroup']} /* Products */ = {{")
    w("\t\t\tisa = PBXGroup;")
    w("\t\t\tchildren = (")
    w(f"\t\t\t\t{pbx['product']} /* BloxLauncher.app */,")
    w("\t\t\t);")
    w("\t\t\tname = Products;")
    w("\t\t\tsourceTree = \"<group>\";")
    w("\t\t};")
    w("\t/* End PBXGroup section */")
    w("")

    # ---- PBXNativeTarget ----
    w("\t/* Begin PBXNativeTarget section */")
    w(f"\t\t{pbx['target']} /* BloxLauncher */ = {{")
    w("\t\t\tisa = PBXNativeTarget;")
    w(f"\t\t\tbuildConfigurationList = {pbx['targetConfigList']} /* Build configuration list for PBXNativeTarget \"BloxLauncher\" */;")
    w("\t\t\tbuildPhases = (")
    w(f"\t\t\t\t{pbx['sourcesPhase']} /* Sources */,")
    w(f"\t\t\t\t{pbx['frameworksPhase']} /* Frameworks */,")
    w(f"\t\t\t\t{pbx['resourcesPhase']} /* Resources */,")
    w("\t\t\t);")
    w("\t\t\tbuildRules = (")
    w("\t\t\t);")
    w("\t\t\tdependencies = (")
    w("\t\t\t);")
    w("\t\t\tname = BloxLauncher;")
    w(f"\t\t\tproductName = BloxLauncher;")
    w(f"\t\t\tproductReference = {pbx['product']} /* BloxLauncher.app */;")
    w("\t\t\tproductType = \"com.apple.product-type.application\";")
    w("\t\t};")
    w("\t/* End PBXNativeTarget section */")
    w("")

    # ---- PBXProject ----
    w("\t/* Begin PBXProject section */")
    w(f"\t\t{pbx['root']} /* Project object */ = {{")
    w("\t\t\tisa = PBXProject;")
    w("\t\t\tattributes = {")
    w("\t\t\t\tBuildIndependentTargetsInParallel = 1;")
    w("\t\t\t\tLastSwiftUpdateCheck = 1600;")
    w("\t\t\t\tLastUpgradeCheck = 1600;")
    w("\t\t\t\tTargetAttributes = {")
    w(f"\t\t\t\t\t{pbx['target']} = {{")
    w("\t\t\t\t\t\tCreatedOnToolsVersion = 16.0;")
    w("\t\t\t\t\t};")
    w("\t\t\t\t};")
    w("\t\t\t};")
    w(f"\t\t\tbuildConfigurationList = {pbx['configList']} /* Build configuration list for PBXProject \"BloxLauncher\" */;")
    w("\t\t\tcompatibilityVersion = \"Xcode 14.0\";")
    w("\t\t\tdevelopmentRegion = en;")
    w("\t\t\thasScannedForEncodings = 0;")
    w("\t\t\tknownRegions = (")
    w("\t\t\t\ten,")
    w("\t\t\t\tBase,")
    w("\t\t\t);")
    w(f"\t\t\tmainGroup = {pbx['mainGroup']};")
    w(f"\t\t\tproductRefGroup = {pbx['productsGroup']} /* Products */;")
    w("\t\t\tprojectDirPath = \"\";")
    w("\t\t\tprojectRoot = \"\";")
    w("\t\t\ttargets = (")
    w(f"\t\t\t\t{pbx['target']} /* BloxLauncher */,")
    w("\t\t\t);")
    w("\t\t};")
    w("\t/* End PBXProject section */")
    w("")

    # ---- PBXResourcesBuildPhase ----
    w("\t/* Begin PBXResourcesBuildPhase section */")
    res_files = ",\n".join(f"\t\t\t\t{buildfile(rel)} /* {os.path.basename(rel)} in Resources */" for rel in RESOURCES)
    w(f"\t\t{pbx['resourcesPhase']} /* Resources */ = {{")
    w("\t\t\tisa = PBXResourcesBuildPhase;")
    w("\t\t\tbuildActionMask = 2147483647;")
    w("\t\t\tfiles = (")
    w(res_files + ",")
    w("\t\t\t);")
    w("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
    w("\t\t};")
    w("\t/* End PBXResourcesBuildPhase section */")
    w("")

    # ---- PBXSourcesBuildPhase ----
    w("\t/* Begin PBXSourcesBuildPhase section */")
    src_files = ",\n".join(f"\t\t\t\t{buildfile(rel)} /* {os.path.basename(rel)} in Sources */" for rel in SOURCES)
    w(f"\t\t{pbx['sourcesPhase']} /* Sources */ = {{")
    w("\t\t\tisa = PBXSourcesBuildPhase;")
    w("\t\t\tbuildActionMask = 2147483647;")
    w("\t\t\tfiles = (")
    w(src_files + ",")
    w("\t\t\t);")
    w("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
    w("\t\t};")
    w("\t/* End PBXSourcesBuildPhase section */")
    w("")

    # ---- XCBuildConfiguration ----
    def config_block(uid_, name, settings):
        w(f"\t\t{uid_} /* {name} */ = {{")
        w("\t\t\tisa = XCBuildConfiguration;")
        w("\t\t\tbuildSettings = {")
        for k, v in settings.items():
            w(f"\t\t\t\t{k} = {v};")
        w("\t\t\t};")
        w(f"\t\t\tname = {name};")
        w("\t\t};")

    w("\t/* Begin XCBuildConfiguration section */")
    config_block(pbx["debugProject"], "Debug", {
        "ALWAYS_SEARCH_USER_PATHS": "NO",
        "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
        "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "AccentColor",
        "CLANG_ANALYZER_NONNULL": "YES",
        "CLANG_ANALYZER_NUMBER_OBJECT_CONVERSION": "YES_AGGRESSIVE",
        "CLANG_CXX_LANGUAGE_STANDARD": "\"gnu++20\"",
        "CLANG_ENABLE_MODULES": "YES",
        "CLANG_ENABLE_OBJC_ARC": "YES",
        "CLANG_ENABLE_OBJC_WEAK": "YES",
        "CLANG_WARN_BLOCK_CAPTURE_AUTORELEASING": "YES",
        "CLANG_WARN_BOOL_CONVERSION": "YES",
        "CLANG_WARN_COMMA": "YES",
        "CLANG_WARN_CONSTANT_CONVERSION": "YES",
        "CLANG_WARN_DEPRECATED_OBJC_IMPLEMENTATIONS": "YES",
        "CLANG_WARN_DIRECT_OBJC_ISA_USAGE": "YES_ERROR",
        "CLANG_WARN_DOCUMENTATION_COMMENTS": "YES",
        "CLANG_WARN_EMPTY_BODY": "YES",
        "CLANG_WARN_ENUM_CONVERSION": "YES",
        "CLANG_WARN_INFINITE_RECURSION": "YES",
        "CLANG_WARN_INT_CONVERSION": "YES",
        "CLANG_WARN_NON_LITERAL_NULL_CONVERSION": "YES",
        "CLANG_WARN_OBJC_IMPLICIT_RETAIN_SELF": "YES",
        "CLANG_WARN_OBJC_LITERAL_CONVERSION": "YES",
        "CLANG_WARN_OBJC_ROOT_CLASS": "YES_ERROR",
        "CLANG_WARN_QUOTED_INCLUDE_IN_FRAMEWORK_HEADER": "YES",
        "CLANG_WARN_RANGE_LOOP_ANALYSIS": "YES",
        "CLANG_WARN_STRICT_PROTOTYPES": "YES",
        "CLANG_WARN_SUSPICIOUS_MOVE": "YES",
        "CLANG_WARN_UNGUARDED_AVAILABILITY": "YES_AGGRESSIVE",
        "CLANG_WARN_UNREACHABLE_CODE": "YES",
        "CLANG_WARN__DUPLICATE_METHOD_MATCH": "YES",
        "COPY_PHASE_STRIP": "NO",
        "DEBUG_INFORMATION_FORMAT": "dwarf",
        "ENABLE_STRICT_OBJC_MSGSEND": "YES",
        "ENABLE_TESTABILITY": "YES",
        "GCC_C_LANGUAGE_STANDARD": "gnu17",
        "GCC_DYNAMIC_NO_PIC": "NO",
        "GCC_NO_COMMON_BLOCKS": "YES",
        "GCC_OPTIMIZATION_LEVEL": "0",
        "GCC_PREPROCESSOR_DEFINITIONS": '("DEBUG=1", "$(inherited)")',
        "GCC_WARN_64_TO_32_BIT_CONVERSION": "YES",
        "GCC_WARN_ABOUT_RETURN_TYPE": "YES_ERROR",
        "GCC_WARN_UNDECLARED_SELECTOR": "YES",
        "GCC_WARN_UNINITIALIZED_AUTOS": "YES_AGGRESSIVE",
        "GCC_WARN_UNUSED_FUNCTION": "YES",
        "GCC_WARN_UNUSED_VARIABLE": "YES",
        "IPHONEOS_DEPLOYMENT_TARGET": "16.0",
        "LOCALIZATION_PREFS": "\"\"",
        "MTL_ENABLE_DEBUG_INFO": "INCLUDE_SOURCE",
        "MTL_FAST_MATH": "YES",
        "ONLY_ACTIVE_ARCH": "YES",
        "SDKROOT": "iphoneos",
        "SWIFT_ACTIVE_COMPILATION_CONDITIONS": "DEBUG",
        "SWIFT_OPTIMIZATION_LEVEL": "\"-Onone\"",
    })
    config_block(pbx["releaseProject"], "Release", {
        "ALWAYS_SEARCH_USER_PATHS": "NO",
        "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
        "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "AccentColor",
        "CLANG_ANALYZER_NONNULL": "YES",
        "CLANG_ANALYZER_NUMBER_OBJECT_CONVERSION": "YES_AGGRESSIVE",
        "CLANG_CXX_LANGUAGE_STANDARD": "\"gnu++20\"",
        "CLANG_ENABLE_MODULES": "YES",
        "CLANG_ENABLE_OBJC_ARC": "YES",
        "CLANG_ENABLE_OBJC_WEAK": "YES",
        "CLANG_WARN_BLOCK_CAPTURE_AUTORELEASING": "YES",
        "CLANG_WARN_BOOL_CONVERSION": "YES",
        "CLANG_WARN_COMMA": "YES",
        "CLANG_WARN_CONSTANT_CONVERSION": "YES",
        "CLANG_WARN_DEPRECATED_OBJC_IMPLEMENTATIONS": "YES",
        "CLANG_WARN_DIRECT_OBJC_ISA_USAGE": "YES_ERROR",
        "CLANG_WARN_DOCUMENTATION_COMMENTS": "YES",
        "CLANG_WARN_EMPTY_BODY": "YES",
        "CLANG_WARN_ENUM_CONVERSION": "YES",
        "CLANG_WARN_INFINITE_RECURSION": "YES",
        "CLANG_WARN_INT_CONVERSION": "YES",
        "CLANG_WARN_NON_LITERAL_NULL_CONVERSION": "YES",
        "CLANG_WARN_OBJC_IMPLICIT_RETAIN_SELF": "YES",
        "CLANG_WARN_OBJC_LITERAL_CONVERSION": "YES",
        "CLANG_WARN_OBJC_ROOT_CLASS": "YES_ERROR",
        "CLANG_WARN_QUOTED_INCLUDE_IN_FRAMEWORK_HEADER": "YES",
        "CLANG_WARN_RANGE_LOOP_ANALYSIS": "YES",
        "CLANG_WARN_STRICT_PROTOTYPES": "YES",
        "CLANG_WARN_SUSPICIOUS_MOVE": "YES",
        "CLANG_WARN_UNGUARDED_AVAILABILITY": "YES_AGGRESSIVE",
        "CLANG_WARN_UNREACHABLE_CODE": "YES",
        "CLANG_WARN__DUPLICATE_METHOD_MATCH": "YES",
        "COPY_PHASE_STRIP": "NO",
        "DEBUG_INFORMATION_FORMAT": "\"dwarf-with-dsym\"",
        "ENABLE_NS_ASSERTIONS": "NO",
        "ENABLE_STRICT_OBJC_MSGSEND": "YES",
        "GCC_C_LANGUAGE_STANDARD": "gnu17",
        "GCC_NO_COMMON_BLOCKS": "YES",
        "GCC_WARN_64_TO_32_BIT_CONVERSION": "YES",
        "GCC_WARN_ABOUT_RETURN_TYPE": "YES_ERROR",
        "GCC_WARN_UNDECLARED_SELECTOR": "YES",
        "GCC_WARN_UNINITIALIZED_AUTOS": "YES_AGGRESSIVE",
        "GCC_WARN_UNUSED_FUNCTION": "YES",
        "GCC_WARN_UNUSED_VARIABLE": "YES",
        "IPHONEOS_DEPLOYMENT_TARGET": "16.0",
        "LOCALIZATION_PREFS": "\"\"",
        "MTL_ENABLE_DEBUG_INFO": "NO",
        "MTL_FAST_MATH": "YES",
        "SDKROOT": "iphoneos",
        "SWIFT_COMPILATION_MODE": "wholemodule",
        "SWIFT_OPTIMIZATION_LEVEL": "\"-O\"",
        "VALIDATE_PRODUCT": "YES",
    })
    target_common = {
        "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
        "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "AccentColor",
        "CODE_SIGN_STYLE": "Automatic",
        "CURRENT_PROJECT_VERSION": "1",
        "GENERATE_INFOPLIST_FILE": "NO",
        "INFOPLIST_FILE": "BloxLauncher/Info.plist",
        "INFOPLIST_KEY_UIApplicationSceneManifest_Generation": "YES",
        "INFOPLIST_KEY_UIApplicationSupportsIndirectInputEvents": "YES",
        "INFOPLIST_KEY_UILaunchScreen_Generation": "YES",
        "IPHONEOS_DEPLOYMENT_TARGET": "16.0",
        "LD_RUNPATH_SEARCH_PATHS": '"$(inherited) @executable_path/Frameworks"',
        "MARKETING_VERSION": "1.0.0",
        "PRODUCT_BUNDLE_IDENTIFIER": "com.blox.launcher",
        "PRODUCT_NAME": "\"$(TARGET_NAME)\"",
        "SWIFT_EMBED_LIBRARIES_WITH_INSTALL": "YES",
        "SWIFT_VERSION": "5.0",
        "TARGETED_DEVICE_FAMILY": "\"1,2\"",
    }
    config_block(pbx["debugTarget"], "Debug", {**target_common, "CODE_SIGN_IDENTITY": "\"-\""})
    config_block(pbx["releaseTarget"], "Release", target_common)
    w("\t/* End XCBuildConfiguration section */")
    w("")

    # ---- XCConfigurationList ----
    w("\t/* Begin XCConfigurationList section */")
    for list_uid, name, d, r in [
        (pbx["configList"], "PBXProject \"BloxLauncher\"", pbx["debugProject"], pbx["releaseProject"]),
        (pbx["targetConfigList"], "PBXNativeTarget \"BloxLauncher\"", pbx["debugTarget"], pbx["releaseTarget"]),
    ]:
        w(f"\t\t{list_uid} /* Build configuration list for {name} */ = {{")
        w("\t\t\tisa = XCConfigurationList;")
        w("\t\t\tbuildConfigurations = (")
        w(f"\t\t\t\t{d} /* Debug */,")
        w(f"\t\t\t\t{r} /* Release */,")
        w("\t\t\t);")
        w("\t\t\tdefaultConfigurationIsVisible = 0;")
        w("\t\t\tdefaultConfigurationName = Release;")
        w("\t\t};")
    w("\t/* End XCConfigurationList section */")
    w("")

    w("\t};")
    w(f"\trootObject = {pbx['root']} /* Project object */;")
    w("}")

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w") as f:
        f.write("\n".join(lines) + "\n")
    print(f"wrote {OUT} ({len(lines)} lines)")


if __name__ == "__main__":
    main()
