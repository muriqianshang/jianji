#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Generate JianJi.xcodeproj (hand-written classic pbxproj) and its shared scheme.

The app target "JianJi" is a SwiftUI iOS app built with the classic explicit
object model (PBXGroup / PBXFileReference / PBXBuildFile), objectVersion 56,
compatibilityVersion "Xcode 14.0".  This is intentionally conservative: every
reference is explicit, so Xcode 14, 15 and 16 all open it without any
"file system synchronized group" (objectVersion 77) requirement.

Outputs (relative to the project root, default = parent of tools/):
    JianJi/JianJi.xcodeproj/project.pbxproj
    JianJi/JianJi.xcodeproj/project.xcworkspace/contents.xcworkspacedata
    JianJi/JianJi.xcodeproj/xcshareddata/xcschemes/JianJi.xcscheme

Design notes
------------
* Object IDs are deterministic: 24 uppercase hex chars = first 96 bits of
  SHA-1("<namespace>|<semantic key>").  Re-running the script is byte-for-byte
  reproducible and IDs stay stable across runs.
* This script does NOT touch the Swift sources, Info.plist or Assets.xcassets;
  those are owned by the app authors.  It only lists them in the project.
* Launch screen: the project does NOT set INFOPLIST_KEY_UILaunchScreen_Generation
  or INFOPLIST_KEY_UIApplicationSceneManifest_Generation, because the hand
  written JianJi/Info.plist already carries UILaunchScreen and
  UIApplicationSceneManifest.  GENERATE_INFOPLIST_FILE = NO.
* Signing: CODE_SIGN_STYLE = Automatic, DEVELOPMENT_TEAM empty, so opening in
  Xcode lets the user pick a team; CI builds unsigned via command line
  overrides (see .github/workflows/build-ipa.yml).

Usage:
    python tools/make_project.py
    python tools/make_project.py --root SOME_DIR   # used by validate_project.py
"""
from __future__ import annotations

import argparse
import hashlib
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
DEFAULT_ROOT = os.path.dirname(HERE)

# ---------------------------------------------------------------------------
# Project constants
# ---------------------------------------------------------------------------
PROJECT_NAME = "JianJi"
TARGET_NAME = "JianJi"
PRODUCT_NAME = "JianJi.app"
BUNDLE_ID = "com.jianji.ledger"
DEPLOYMENT_TARGET = "16.0"
SWIFT_VERSION = "5.0"
MARKETING_VERSION = "1.0.0"
CURRENT_PROJECT_VERSION = "1"
INFO_PLIST = "JianJi/Info.plist"          # relative to project dir (SRCROOT)
SOURCE_GROUP_NAME = "JianJi"              # PBXGroup path, relative to project dir
ASSETS_NAME = "Assets.xcassets"
INFO_PLIST_NAME = "Info.plist"
XCODE_COMPAT_VERSION = "Xcode 14.0"
OBJECT_VERSION = "56"
LAST_UPGRADE = "1430"                     # Xcode 14.3, opens fine in Xcode 15/16
TOOLS_VERSION = "14.0"

SWIFT_SOURCES = [
    "JianJiApp.swift",
    "Models.swift",
    "LedgerStore.swift",
    "Theme.swift",
    "Components.swift",
    "RootView.swift",
    "HomeView.swift",
    "RecordView.swift",
    "StatsView.swift",
    "ProfileView.swift",
]

# Stable object-id namespace.  Bump only if the id scheme itself changes.
ID_NAMESPACE = "com.jianji.ledger.xcodeproj.v1"


def oid(key: str) -> str:
    """Deterministic 24-char uppercase hex object id for a semantic key."""
    digest = hashlib.sha1((ID_NAMESPACE + "|" + key).encode("utf-8")).hexdigest()
    return digest[:24].upper()


# Semantic keys (kept together so cross references are easy to audit).
K_PROJECT = "project"
K_MAIN_GROUP = "group:main"
K_PRODUCTS_GROUP = "group:Products"
K_SOURCE_GROUP = "group:" + SOURCE_GROUP_NAME
K_TARGET = "target:" + TARGET_NAME
K_APP_REF = "fileref:" + PRODUCT_NAME
K_PLIST_REF = "fileref:" + INFO_PLIST_NAME
K_ASSETS_REF = "fileref:" + ASSETS_NAME
K_SOURCES_PHASE = "phase:Sources"
K_FRAMEWORKS_PHASE = "phase:Frameworks"
K_RESOURCES_PHASE = "phase:Resources"
K_PROJECT_CFG_LIST = "cfglist:project"
K_TARGET_CFG_LIST = "cfglist:target"


def k_fileref(name: str) -> str:
    return "fileref:" + name


def k_buildfile(name: str, phase: str) -> str:
    return "buildfile:%s:%s" % (name, phase)


def k_config(scope: str, name: str) -> str:
    return "cfg:%s:%s" % (scope, name)


# ---------------------------------------------------------------------------
# Build settings (kept deliberately close to Xcode 14's default iOS App
# template, with the JianJi-specific values layered on top).
# ---------------------------------------------------------------------------
_WARNINGS = {
    "ALWAYS_SEARCH_USER_PATHS": "NO",
    "CLANG_ANALYZER_NONNULL": "YES",
    "CLANG_ANALYZER_NUMBER_OBJECT_CONVERSION": "YES_AGGRESSIVE",
    "CLANG_CXX_LANGUAGE_STANDARD": "gnu++20",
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
    "ENABLE_STRICT_OBJC_MSGSEND": "YES",
    "GCC_C_LANGUAGE_STANDARD": "gnu17",
    "GCC_NO_COMMON_BLOCKS": "YES",
    "GCC_WARN_64_TO_32_BIT_CONVERSION": "YES",
    "GCC_WARN_ABOUT_RETURN_TYPE": "YES_ERROR",
    "GCC_WARN_UNDECLARED_SELECTOR": "YES",
    "GCC_WARN_UNINITIALIZED_AUTOS": "YES_AGGRESSIVE",
    "GCC_WARN_UNUSED_FUNCTION": "YES",
    "GCC_WARN_UNUSED_VARIABLE": "YES",
    "IPHONEOS_DEPLOYMENT_TARGET": DEPLOYMENT_TARGET,
    "SDKROOT": "iphoneos",
}

PROJECT_DEBUG = dict(_WARNINGS)
PROJECT_DEBUG.update({
    "DEBUG_INFORMATION_FORMAT": "dwarf",
    "ENABLE_TESTABILITY": "YES",
    "GCC_DYNAMIC_NO_PIC": "NO",
    "GCC_OPTIMIZATION_LEVEL": "0",
    "GCC_PREPROCESSOR_DEFINITIONS": ["DEBUG=1", "$(inherited)"],
    "MTL_ENABLE_DEBUG_INFO": "INCLUDE_SOURCE",
    "ONLY_ACTIVE_ARCH": "YES",
    "SWIFT_ACTIVE_COMPILATION_CONDITIONS": "DEBUG $(inherited)",
    "SWIFT_OPTIMIZATION_LEVEL": "-Onone",
})
PROJECT_DEBUG = dict(sorted(PROJECT_DEBUG.items()))

PROJECT_RELEASE = dict(_WARNINGS)
PROJECT_RELEASE.update({
    "DEBUG_INFORMATION_FORMAT": "dwarf-with-dsym",
    "ENABLE_NS_ASSERTIONS": "NO",
    "MTL_ENABLE_DEBUG_INFO": "NO",
    "SWIFT_COMPILATION_MODE": "wholemodule",
    "VALIDATE_PRODUCT": "YES",
})
PROJECT_RELEASE = dict(sorted(PROJECT_RELEASE.items()))

# Target-level settings: identical for Debug and Release.
TARGET_SETTINGS = {
    "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
    "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "AccentColor",
    "CODE_SIGN_STYLE": "Automatic",
    "CURRENT_PROJECT_VERSION": CURRENT_PROJECT_VERSION,
    "DEVELOPMENT_TEAM": "",
    "ENABLE_PREVIEWS": "YES",
    "GENERATE_INFOPLIST_FILE": "NO",
    "INFOPLIST_FILE": INFO_PLIST,
    "IPHONEOS_DEPLOYMENT_TARGET": DEPLOYMENT_TARGET,
    "LD_RUNPATH_SEARCH_PATHS": ["$(inherited)", "@executable_path/Frameworks"],
    "MARKETING_VERSION": MARKETING_VERSION,
    "PRODUCT_BUNDLE_IDENTIFIER": BUNDLE_ID,
    "PRODUCT_NAME": "$(TARGET_NAME)",
    "SUPPORTED_PLATFORMS": "iphoneos iphonesimulator",
    "SUPPORTS_MACCATALYST": "NO",
    "SWIFT_EMIT_LOC_STRINGS": "NO",
    "SWIFT_VERSION": SWIFT_VERSION,
    "TARGETED_DEVICE_FAMILY": "1",
}
TARGET_SETTINGS = dict(sorted(TARGET_SETTINGS.items()))

# ---------------------------------------------------------------------------
# Tiny OpenStep-plist (pbxproj) emitter
# ---------------------------------------------------------------------------
_BARE_RE = re.compile(r"^[A-Za-z0-9_./]+$")


class Ref:
    """A reference to another object, rendered as ``ID /* comment */``."""

    __slots__ = ("id", "comment")

    def __init__(self, id_: str, comment: str):
        self.id = id_
        self.comment = comment


def ref(key: str, comment: str) -> Ref:
    return Ref(oid(key), comment)


def quote(s: str) -> str:
    """Quote a pbxproj scalar when it is not a safe bare token."""
    s = str(s)
    if s and _BARE_RE.match(s) and not s.startswith("//"):
        return s
    escaped = s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")
    return '"' + escaped + '"'


def emit(value, indent: int, inline: bool = False) -> str:
    """Render a pbxproj value at the given indentation level (tabs)."""
    if isinstance(value, Ref):
        return "%s /* %s */" % (value.id, value.comment)
    if isinstance(value, dict):
        simple = all(not isinstance(x, (dict, list)) for x in value.values())
        # Small leaf dictionaries (e.g. TargetAttributes entries) are rendered
        # on one line the way Xcode does; real buildSettings blocks stay
        # one-key-per-line.
        if inline or (simple and len(value) <= 6):
            body = "".join(
                "%s = %s; " % (quote(k), emit(v, indent, inline=True))
                for k, v in value.items()
            )
            return "{" + body + "}"
        pad = "\t" * indent
        inner = "\t" * (indent + 1)
        lines = [
            "%s%s = %s;" % (inner, quote(k), emit(v, indent + 1))
            for k, v in value.items()
        ]
        return "{\n" + "\n".join(lines) + "\n" + pad + "}"
    if isinstance(value, list):
        pad = "\t" * indent
        inner = "\t" * (indent + 1)
        if not value:
            return "(\n" + inner + ")"
        items = [
            "%s%s," % (inner, emit(v, indent + 1, inline=True)) for v in value
        ]
        return "(\n" + "\n".join(items) + "\n" + pad + ")"
    if isinstance(value, bool):
        return "YES" if value else "NO"
    if isinstance(value, int):
        return str(value)
    return quote(value)


SECTION_ORDER = [
    "PBXBuildFile",
    "PBXFileReference",
    "PBXFrameworksBuildPhase",
    "PBXGroup",
    "PBXNativeTarget",
    "PBXProject",
    "PBXResourcesBuildPhase",
    "PBXSourcesBuildPhase",
    "XCBuildConfiguration",
    "XCConfigurationList",
]


class ProjectBuilder:
    def __init__(self) -> None:
        self.sections: dict[str, list[tuple[str, str, dict]]] = {
            isa: [] for isa in SECTION_ORDER
        }
        self.id_to_comment: dict[str, str] = {}

    def add(self, isa: str, key: str, comment: str, fields: dict) -> str:
        id_ = oid(key)
        if id_ in self.id_to_comment:
            raise RuntimeError(
                "object id collision for key %r (already used by %r)"
                % (key, self.id_to_comment[id_])
            )
        self.id_to_comment[id_] = comment
        if "isa" in fields:
            raise AssertionError("do not pass isa in fields for %s" % key)
        body = {"isa": isa}
        body.update(fields)
        self.sections[isa].append((id_, comment, body))
        return id_

    def render(self, project_id: str) -> str:
        out = [
            "// !$*UTF8*$!",
            "{",
            "\tarchiveVersion = 1;",
            "\tclasses = {",
            "\t};",
            "\tobjectVersion = %s;" % OBJECT_VERSION,
            "\tobjects = {",
            "",
        ]
        for isa in SECTION_ORDER:
            entries = sorted(self.sections[isa], key=lambda e: (e[1].lower(), e[0]))
            out.append("/* Begin %s section */" % isa)
            for id_, comment, body in entries:
                out.append(
                    "\t\t%s /* %s */ = %s;" % (id_, comment, emit(body, 2))
                )
            out.append("/* End %s section */" % isa)
            out.append("")
        out.append("\t};")
        out.append("\trootObject = %s /* Project object */;" % project_id)
        out.append("}")
        return "\n".join(out) + "\n"


def build_pbxproj() -> tuple[str, dict[str, str]]:
    """Build the project text and return (text, semantic-key -> object-id map)."""
    b = ProjectBuilder()

    # --- ids used for cross references (pure functions of the keys) --------
    target_id = oid(K_TARGET)
    project_id = oid(K_PROJECT)
    main_group_id = oid(K_MAIN_GROUP)
    products_group_id = oid(K_PRODUCTS_GROUP)
    source_group_id = oid(K_SOURCE_GROUP)

    # --- file references ----------------------------------------------------
    for name in SWIFT_SOURCES:
        b.add("PBXFileReference", k_fileref(name), name, {
            "lastKnownFileType": "sourcecode.swift",
            "path": name,
            "sourceTree": "<group>",
        })
    b.add("PBXFileReference", K_PLIST_REF, INFO_PLIST_NAME, {
        "lastKnownFileType": "text.plist.xml",
        "path": INFO_PLIST_NAME,
        "sourceTree": "<group>",
    })
    b.add("PBXFileReference", K_ASSETS_REF, ASSETS_NAME, {
        "lastKnownFileType": "folder.assetcatalog",
        "path": ASSETS_NAME,
        "sourceTree": "<group>",
    })
    b.add("PBXFileReference", K_APP_REF, PRODUCT_NAME, {
        "explicitFileType": "wrapper.application",
        "includeInIndex": "0",
        "path": PRODUCT_NAME,
        "sourceTree": "BUILT_PRODUCTS_DIR",
    })

    # --- build files --------------------------------------------------------
    source_build_refs = []
    for name in SWIFT_SOURCES:
        key = k_buildfile(name, "Sources")
        bf_id = b.add("PBXBuildFile", key, "%s in Sources" % name, {
            "fileRef": ref(k_fileref(name), name),
        })
        source_build_refs.append(Ref(bf_id, "%s in Sources" % name))

    assets_bf_id = b.add(
        "PBXBuildFile", k_buildfile(ASSETS_NAME, "Resources"),
        "%s in Resources" % ASSETS_NAME,
        {"fileRef": ref(K_ASSETS_REF, ASSETS_NAME)},
    )
    assets_build_ref = Ref(assets_bf_id, "%s in Resources" % ASSETS_NAME)

    # --- groups -------------------------------------------------------------
    source_children = [ref(k_fileref(n), n) for n in SWIFT_SOURCES]
    source_children.append(ref(K_ASSETS_REF, ASSETS_NAME))
    source_children.append(ref(K_PLIST_REF, INFO_PLIST_NAME))
    b.add("PBXGroup", K_SOURCE_GROUP, SOURCE_GROUP_NAME, {
        "children": source_children,
        "path": SOURCE_GROUP_NAME,
        "sourceTree": "<group>",
    })
    b.add("PBXGroup", K_PRODUCTS_GROUP, "Products", {
        "children": [ref(K_APP_REF, PRODUCT_NAME)],
        "name": "Products",
        "sourceTree": "<group>",
    })
    # The root (main) group is virtual: no name/path, exactly like the group
    # Xcode's own project template emits.
    b.add("PBXGroup", K_MAIN_GROUP, "Main", {
        "children": [
            ref(K_SOURCE_GROUP, SOURCE_GROUP_NAME),
            ref(K_PRODUCTS_GROUP, "Products"),
        ],
        "sourceTree": "<group>",
    })

    # --- build phases -------------------------------------------------------
    b.add("PBXSourcesBuildPhase", K_SOURCES_PHASE, "Sources", {
        "buildActionMask": "2147483647",
        "files": source_build_refs,
        "runOnlyForDeploymentPostprocessing": "0",
    })
    b.add("PBXFrameworksBuildPhase", K_FRAMEWORKS_PHASE, "Frameworks", {
        "buildActionMask": "2147483647",
        "files": [],
        "runOnlyForDeploymentPostprocessing": "0",
    })
    b.add("PBXResourcesBuildPhase", K_RESOURCES_PHASE, "Resources", {
        "buildActionMask": "2147483647",
        "files": [assets_build_ref],
        "runOnlyForDeploymentPostprocessing": "0",
    })

    # --- configurations -----------------------------------------------------
    b.add("XCBuildConfiguration", k_config("project", "Debug"), "Debug", {
        "buildSettings": PROJECT_DEBUG,
        "name": "Debug",
    })
    b.add("XCBuildConfiguration", k_config("project", "Release"), "Release", {
        "buildSettings": PROJECT_RELEASE,
        "name": "Release",
    })
    b.add("XCBuildConfiguration", k_config("target", "Debug"), "Debug", {
        "buildSettings": TARGET_SETTINGS,
        "name": "Debug",
    })
    b.add("XCBuildConfiguration", k_config("target", "Release"), "Release", {
        "buildSettings": TARGET_SETTINGS,
        "name": "Release",
    })
    b.add("XCConfigurationList", K_PROJECT_CFG_LIST,
          'Build configuration list for PBXProject "%s"' % PROJECT_NAME, {
              "buildConfigurations": [
                  ref(k_config("project", "Debug"), "Debug"),
                  ref(k_config("project", "Release"), "Release"),
              ],
              "defaultConfigurationIsVisible": "0",
              "defaultConfigurationName": "Release",
          })
    b.add("XCConfigurationList", K_TARGET_CFG_LIST,
          'Build configuration list for PBXNativeTarget "%s"' % TARGET_NAME, {
              "buildConfigurations": [
                  ref(k_config("target", "Debug"), "Debug"),
                  ref(k_config("target", "Release"), "Release"),
              ],
              "defaultConfigurationIsVisible": "0",
              "defaultConfigurationName": "Release",
          })

    # --- target -------------------------------------------------------------
    b.add("PBXNativeTarget", K_TARGET, TARGET_NAME, {
        "buildConfigurationList": ref(
            K_TARGET_CFG_LIST,
            'Build configuration list for PBXNativeTarget "%s"' % TARGET_NAME,
        ),
        "buildPhases": [
            ref(K_SOURCES_PHASE, "Sources"),
            ref(K_FRAMEWORKS_PHASE, "Frameworks"),
            ref(K_RESOURCES_PHASE, "Resources"),
        ],
        "buildRules": [],
        "dependencies": [],
        "name": TARGET_NAME,
        "productName": TARGET_NAME,
        "productReference": ref(K_APP_REF, PRODUCT_NAME),
        "productType": "com.apple.product-type.application",
    })

    # --- project ------------------------------------------------------------
    b.add("PBXProject", K_PROJECT, "Project object", {
        "attributes": {
            "BuildIndependentTargetsInParallel": "1",
            "LastSwiftUpdateCheck": LAST_UPGRADE,
            "LastUpgradeCheck": LAST_UPGRADE,
            "TargetAttributes": {
                target_id: {"CreatedOnToolsVersion": TOOLS_VERSION},
            },
        },
        "buildConfigurationList": ref(
            K_PROJECT_CFG_LIST,
            'Build configuration list for PBXProject "%s"' % PROJECT_NAME,
        ),
        "compatibilityVersion": XCODE_COMPAT_VERSION,
        "developmentRegion": "en",
        "hasScannedForEncodings": "0",
        "knownRegions": ["en", "Base"],
        "mainGroup": ref(K_MAIN_GROUP, "Main"),
        "productRefGroup": ref(K_PRODUCTS_GROUP, "Products"),
        "projectDirPath": "",
        "projectRoot": "",
        "targets": [ref(K_TARGET, TARGET_NAME)],
    })

    # sanity: the IDs we captured for cross references must be the real ones
    assert main_group_id in b.id_to_comment
    assert products_group_id in b.id_to_comment
    assert source_group_id in b.id_to_comment

    ids = {
        "project": project_id,
        "target": target_id,
        "mainGroup": main_group_id,
        "productsGroup": products_group_id,
        "sourceGroup": source_group_id,
        "appRef": oid(K_APP_REF),
        "infoPlistRef": oid(K_PLIST_REF),
        "assetsRef": oid(K_ASSETS_REF),
        "sourcesPhase": oid(K_SOURCES_PHASE),
        "frameworksPhase": oid(K_FRAMEWORKS_PHASE),
        "resourcesPhase": oid(K_RESOURCES_PHASE),
        "projectCfgList": oid(K_PROJECT_CFG_LIST),
        "targetCfgList": oid(K_TARGET_CFG_LIST),
        "targetDebugCfg": oid(k_config("target", "Debug")),
        "targetReleaseCfg": oid(k_config("target", "Release")),
    }
    for name in SWIFT_SOURCES:
        ids["fileref:" + name] = oid(k_fileref(name))
    return b.render(project_id), ids


# ---------------------------------------------------------------------------
# Shared scheme
# ---------------------------------------------------------------------------
def build_scheme(target_id: str) -> str:
    lines = [
        '<?xml version="1.0" encoding="UTF-8"?>',
        "<Scheme",
        '   LastUpgradeVersion = "%s"' % LAST_UPGRADE,
        '   version = "1.7">',
        "   <BuildAction",
        '      parallelizeBuildables = "YES"',
        '      buildImplicitDependencies = "YES">',
        "      <BuildActionEntries>",
        "         <BuildActionEntry",
        '            buildForTesting = "YES"',
        '            buildForRunning = "YES"',
        '            buildForProfiling = "YES"',
        '            buildForArchiving = "YES"',
        '            buildForAnalyzing = "YES">',
        "            <BuildableReference",
        '               BuildableIdentifier = "primary"',
        '               BlueprintIdentifier = "%s"' % target_id,
        '               BuildableName = "%s"' % PRODUCT_NAME,
        '               BlueprintName = "%s"' % TARGET_NAME,
        '               ReferencedContainer = "container:%s.xcodeproj">' % PROJECT_NAME,
        "            </BuildableReference>",
        "         </BuildActionEntry>",
        "      </BuildActionEntries>",
        "   </BuildAction>",
        "   <TestAction",
        '      buildConfiguration = "Debug"',
        '      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"',
        '      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"',
        '      shouldUseLaunchSchemeArgsEnv = "YES"',
        '      shouldAutocreateTestPlan = "YES">',
        "      <Testables>",
        "      </Testables>",
        "   </TestAction>",
        "   <LaunchAction",
        '      buildConfiguration = "Debug"',
        '      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"',
        '      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"',
        '      launchStyle = "0"',
        '      useCustomWorkingDirectory = "NO"',
        '      ignoresPersistentStateOnLaunch = "NO"',
        '      debugDocumentVersioning = "YES"',
        '      debugServiceExtension = "internal"',
        '      allowLocationSimulation = "YES">',
        "      <BuildableProductRunnable",
        '         runnableDebuggingMode = "0">',
        "         <BuildableReference",
        '            BuildableIdentifier = "primary"',
        '            BlueprintIdentifier = "%s"' % target_id,
        '            BuildableName = "%s"' % PRODUCT_NAME,
        '            BlueprintName = "%s"' % TARGET_NAME,
        '            ReferencedContainer = "container:%s.xcodeproj">' % PROJECT_NAME,
        "         </BuildableReference>",
        "      </BuildableProductRunnable>",
        "   </LaunchAction>",
        "   <ProfileAction",
        '      buildConfiguration = "Release"',
        '      shouldUseLaunchSchemeArgsEnv = "YES"',
        '      savedToolIdentifier = ""',
        '      useCustomWorkingDirectory = "NO"',
        '      debugDocumentVersioning = "YES">',
        "      <BuildableProductRunnable",
        '         runnableDebuggingMode = "0">',
        "         <BuildableReference",
        '            BuildableIdentifier = "primary"',
        '            BlueprintIdentifier = "%s"' % target_id,
        '            BuildableName = "%s"' % PRODUCT_NAME,
        '            BlueprintName = "%s"' % TARGET_NAME,
        '            ReferencedContainer = "container:%s.xcodeproj">' % PROJECT_NAME,
        "         </BuildableReference>",
        "      </BuildableProductRunnable>",
        "   </ProfileAction>",
        "   <AnalyzeAction",
        '      buildConfiguration = "Debug">',
        "   </AnalyzeAction>",
        "   <ArchiveAction",
        '      buildConfiguration = "Release"',
        '      revealArchiveInOrganizer = "YES">',
        "   </ArchiveAction>",
        "</Scheme>",
        "",
    ]
    return "\n".join(lines)


WORKSPACE_DATA = """<?xml version="1.0" encoding="UTF-8"?>
<Workspace
   version = "1.0">
   <FileRef
      location = "self:">
   </FileRef>
</Workspace>
"""


def write_text(path: str, text: str) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(text)


def generate(root: str) -> dict[str, str]:
    project_dir = os.path.join(root, "JianJi", "JianJi.xcodeproj")
    pbxproj_text, ids = build_pbxproj()
    scheme_text = build_scheme(ids["target"])

    files = {
        os.path.join(project_dir, "project.pbxproj"): pbxproj_text,
        os.path.join(project_dir, "project.xcworkspace", "contents.xcworkspacedata"):
            WORKSPACE_DATA,
        os.path.join(project_dir, "xcshareddata", "xcschemes", "JianJi.xcscheme"):
            scheme_text,
    }
    for path, text in files.items():
        write_text(path, text)
    return ids


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description="Generate JianJi.xcodeproj")
    ap.add_argument(
        "--root", default=DEFAULT_ROOT,
        help="project root (the directory that contains JianJi/); default: %(default)s",
    )
    args = ap.parse_args(argv)
    root = os.path.abspath(args.root)

    ids = generate(root)
    project_dir = os.path.join(root, "JianJi", "JianJi.xcodeproj")

    print("Generated Xcode project under: %s" % project_dir)
    print("  objectVersion=%s, compatibilityVersion=%r, Xcode target=%s"
          % (OBJECT_VERSION, XCODE_COMPAT_VERSION, TARGET_NAME))
    print("  Outputs:")
    print("    - project.pbxproj")
    print("    - project.xcworkspace/contents.xcworkspacedata")
    print("    - xcshareddata/xcschemes/JianJi.xcscheme")
    print("  Object IDs (SHA-1 of '%s|<key>', first 24 hex chars):" % ID_NAMESPACE)
    for key in sorted(ids):
        print("    %-22s %s" % (key + ":", ids[key]))

    missing = [n for n in SWIFT_SOURCES
               if not os.path.exists(os.path.join(root, "JianJi", "JianJi", n))]
    if missing:
        print("  NOTE: source files not present yet (owned by app authors): %s"
              % ", ".join(missing))
    if not os.path.exists(os.path.join(root, "JianJi", "JianJi", INFO_PLIST_NAME)):
        print("  NOTE: JianJi/Info.plist not present yet (owned by app authors)")
    if not os.path.exists(os.path.join(root, "JianJi", "JianJi", ASSETS_NAME)):
        print("  NOTE: JianJi/Assets.xcassets not present yet")
    return 0


if __name__ == "__main__":
    sys.exit(main())
