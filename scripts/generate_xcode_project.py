#!/usr/bin/env python3
"""Generate the checked-in Xcode project from the real, deterministic source tree.

Python 3 standard library only. Run from anywhere: target membership follows
AIKeyboard/, KeyboardExtension/ and Shared/ Swift sources. No signing or secrets.
"""
from __future__ import annotations
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PROJECT = ROOT / "AIKeyboard.xcodeproj"
SCHEME = PROJECT / "xcshareddata" / "xcschemes" / "AIKeyboard.xcscheme"

# Stable semantic GUIDs keep diffs small when files are added.
def guid(key: str) -> str:
    return hashlib.sha1(("AIKeyboard.v1." + key).encode()).hexdigest()[:24].upper()

class Ref(str):
    pass

def r(key: str) -> Ref:
    return Ref(guid(key))

objects: dict[str, dict] = {}

def make(key: str, isa: str, **attrs):
    assert guid(key) not in objects, key
    objects[guid(key)] = {"isa": isa, **attrs}
    return r(key)

def encode(value, indent=0):
    tab = "\t" * indent
    if isinstance(value, Ref):
        return str(value)
    if isinstance(value, bool):
        return "YES" if value else "NO"
    if isinstance(value, int):
        return str(value)
    if isinstance(value, str):
        return json.dumps(value, ensure_ascii=True)
    if isinstance(value, (list, tuple)):
        if not value:
            return "()"
        return "(\n" + "".join(tab + "\t" + encode(item, indent + 1) + ",\n" for item in value) + tab + ")"
    if isinstance(value, dict):
        if not value:
            return "{}"
        return "{\n" + "".join(tab + "\t" + (str(k) if str(k).replace("_", "").isalnum() else encode(str(k))) + " = " + encode(v, indent + 1) + ";\n" for k, v in value.items()) + tab + "}"
    raise TypeError(type(value))

def file_ref(path: str, typ: str):
    return make("file:" + path, "PBXFileReference", lastKnownFileType=typ, path=path, sourceTree="SOURCE_ROOT")

def files(folder: str) -> list[str]:
    return sorted(p.relative_to(ROOT).as_posix() for p in (ROOT / folder).rglob("*.swift") if p.is_file())

host_files, extension_files, shared_files = files("AIKeyboard"), files("KeyboardExtension"), files("Shared")
if not any(p.endswith("AIKeyboardApp.swift") for p in host_files):
    raise SystemExit("Host app entrypoint missing")
if not any(p.endswith("KeyboardViewController.swift") for p in extension_files):
    raise SystemExit("Keyboard extension entrypoint missing")

all_swift = host_files + extension_files + shared_files
refs = {p: file_ref(p, "sourcecode.swift") for p in all_swift}
for p, typ in [
    ("AIKeyboard/Info.plist", "text.plist.xml"),
    ("KeyboardExtension/Info.plist", "text.plist.xml"),
    ("AIKeyboard/PrivacyInfo.xcprivacy", "text.plist.xml"),
    ("KeyboardExtension/PrivacyInfo.xcprivacy", "text.plist.xml"),
    ("AIKeyboard/Assets.xcassets", "folder.assetcatalog"),
    ("Config/SharedAppGroup.entitlements", "text.plist.entitlements"),
    ("Config/SharedSigning.xcconfig", "text.xcconfig"),
]:
    if not (ROOT / p).exists():
        raise SystemExit(f"Missing project input: {p}")
    refs[p] = file_ref(p, typ)

def group(key, name, children):
    return make("group:" + key, "PBXGroup", children=children, name=name, sourceTree="<group>")

products = [
    make("product:host", "PBXFileReference", explicitFileType="wrapper.application", includeInIndex=0, path="AIKeyboard.app", sourceTree="BUILT_PRODUCTS_DIR"),
    make("product:extension", "PBXFileReference", explicitFileType="wrapper.app-extension", includeInIndex=0, path="KeyboardExtension.appex", sourceTree="BUILT_PRODUCTS_DIR"),
]
host_group = group("host", "AIKeyboard", [refs[p] for p in host_files] + [refs[p] for p in ("AIKeyboard/Info.plist", "AIKeyboard/PrivacyInfo.xcprivacy", "AIKeyboard/Assets.xcassets")])
ext_group = group("extension", "KeyboardExtension", [refs[p] for p in extension_files] + [refs["KeyboardExtension/Info.plist"], refs["KeyboardExtension/PrivacyInfo.xcprivacy"]])
shared_group = group("shared", "Shared", [refs[p] for p in shared_files])
config_group = group("config", "Config", [refs["Config/SharedAppGroup.entitlements"], refs["Config/SharedSigning.xcconfig"]])
products_group = group("products", "Products", products)
main_group = make("group:main", "PBXGroup", children=[host_group,ext_group,shared_group,config_group,products_group], sourceTree="<group>")

def build_file(target, path):
    return make("build:" + target + ":" + path, "PBXBuildFile", fileRef=refs[path])

def phase(target, kind, paths=()):
    return make("phase:" + target + ":" + kind, "PBX" + kind + "BuildPhase",
                buildActionMask=2147483647, files=[build_file(target, p) for p in paths], runOnlyForDeploymentPostprocessing=0)

host_sources = phase("host", "Sources", host_files + shared_files)
ext_sources = phase("extension", "Sources", extension_files + shared_files)
host_frameworks = phase("host", "Frameworks")
ext_frameworks = phase("extension", "Frameworks")
host_resources = phase("host", "Resources", ["AIKeyboard/Assets.xcassets","AIKeyboard/PrivacyInfo.xcprivacy"])
ext_resources = phase("extension", "Resources", ["KeyboardExtension/PrivacyInfo.xcprivacy"])
embed_file = make("build:host:embed", "PBXBuildFile", fileRef=products[1], settings={"ATTRIBUTES":["RemoveHeadersOnCopy"]})
embed = make("phase:host:embed", "PBXCopyFilesBuildPhase", buildActionMask=2147483647, dstPath="", dstSubfolderSpec=13, files=[embed_file], name="Embed App Extensions", runOnlyForDeploymentPostprocessing=0)

base = {
    "CLANG_ENABLE_MODULES":"YES","CLANG_ENABLE_OBJC_ARC":"YES",
    "IPHONEOS_DEPLOYMENT_TARGET":"15.0","SDKROOT":"iphoneos",
    "SWIFT_VERSION":"5.0","SUPPORTED_PLATFORMS":"iphoneos iphonesimulator",
    "SUPPORTS_MACCATALYST":"NO","TARGETED_DEVICE_FAMILY":"1,2",
    "MARKETING_VERSION":"1.1.0","CURRENT_PROJECT_VERSION":"2",
    "APP_GROUP_IDENTIFIER":"group.com.rivalic.aikeyboard.shared",
    "ENABLE_USER_SCRIPT_SANDBOXING":"YES",
}
host = {
    "PRODUCT_NAME":"$(TARGET_NAME)","PRODUCT_BUNDLE_IDENTIFIER":"com.rivalic.aikeyboard",
    "GENERATE_INFOPLIST_FILE":"NO","INFOPLIST_FILE":"AIKeyboard/Info.plist",
    "CODE_SIGN_STYLE":"Automatic","ASSETCATALOG_COMPILER_APPICON_NAME":"AppIcon",
    "SKIP_INSTALL":"NO","LD_RUNPATH_SEARCH_PATHS":["$(inherited)","@executable_path/Frameworks"],
}
extension = {
    "PRODUCT_NAME":"$(TARGET_NAME)","PRODUCT_BUNDLE_IDENTIFIER":"com.rivalic.aikeyboard.KeyboardExtension",
    "GENERATE_INFOPLIST_FILE":"NO","INFOPLIST_FILE":"KeyboardExtension/Info.plist",
    "CODE_SIGN_STYLE":"Automatic","APPLICATION_EXTENSION_API_ONLY":"YES",
    "SKIP_INSTALL":"YES","LD_RUNPATH_SEARCH_PATHS":["$(inherited)","@executable_path/Frameworks","@executable_path/../../Frameworks"],
}

def configuration_list(target, specific):
    configs=[]
    for name in ("Debug","Release"):
        settings=dict(specific)
        if target=="project":
            settings.update(base)
            settings.update({"DEBUG_INFORMATION_FORMAT":"dwarf" if name=="Debug" else "dwarf-with-dsym",
                             "SWIFT_OPTIMIZATION_LEVEL":"-Onone" if name=="Debug" else "-O"})
            if name=="Debug":
                settings.update({"SWIFT_ACTIVE_COMPILATION_CONDITIONS":"DEBUG $(inherited)","ENABLE_TESTABILITY":"YES","ONLY_ACTIVE_ARCH":"YES"})
            else:
                settings.update({"SWIFT_COMPILATION_MODE":"wholemodule","VALIDATE_PRODUCT":"YES"})
        configs.append(make("config:" + target + ":" + name,"XCBuildConfiguration",buildSettings=settings,name=name))
    return make("configlist:" + target, "XCConfigurationList",buildConfigurations=configs,defaultConfigurationIsVisible=0,defaultConfigurationName="Release")

project_configs = configuration_list("project", {})
host_configs = configuration_list("host", host)
ext_configs = configuration_list("extension", extension)
proxy = make("proxy:extension", "PBXContainerItemProxy",containerPortal=r("project"),proxyType=1,remoteGlobalIDString=r("target:extension"),remoteInfo="KeyboardExtension")
dep = make("dependency:extension","PBXTargetDependency",target=r("target:extension"),targetProxy=proxy)
ext_target = make("target:extension","PBXNativeTarget",buildConfigurationList=ext_configs,buildPhases=[ext_sources,ext_frameworks,ext_resources],buildRules=[],dependencies=[],name="KeyboardExtension",productName="KeyboardExtension",productReference=products[1],productType="com.apple.product-type.app-extension")
host_target=make("target:host","PBXNativeTarget",buildConfigurationList=host_configs,buildPhases=[host_sources,host_frameworks,host_resources,embed],buildRules=[],dependencies=[dep],name="AIKeyboard",productName="AIKeyboard",productReference=products[0],productType="com.apple.product-type.application")
project=make("project","PBXProject",attributes={"BuildIndependentTargetsInParallel":"YES","LastSwiftUpdateCheck":1600,"LastUpgradeCheck":1600,"TargetAttributes":{host_target:{"CreatedOnToolsVersion":"16.0","ProvisioningStyle":"Automatic"},ext_target:{"CreatedOnToolsVersion":"16.0","ProvisioningStyle":"Automatic"}}},buildConfigurationList=project_configs,compatibilityVersion="Xcode 14.0",developmentRegion="en",hasScannedForEncodings=0,knownRegions=["en","Base"],mainGroup=main_group,productRefGroup=products_group,projectDirPath="",projectRoot="",targets=[host_target,ext_target])

def assert_refs(value):
    if isinstance(value,Ref):
        assert str(value) in objects, f"Unresolved object {value}"
    elif isinstance(value,dict):
        for k,v in value.items():
            if isinstance(k,Ref): assert_refs(k)
            assert_refs(v)
    elif isinstance(value,list):
        for v in value: assert_refs(v)

assert_refs(objects)
content = {"archiveVersion":1,"classes":{},"objectVersion":56,"objects":objects,"rootObject":project}
PROJECT.mkdir(exist_ok=True)
(PROJECT/"project.pbxproj").write_text("// !$*UTF8*$!\n" + encode(content) + "\n",encoding="utf-8")
SCHEME.parent.mkdir(parents=True,exist_ok=True)
buildref = f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{host_target}" BuildableName="AIKeyboard.app" BlueprintName="AIKeyboard" ReferencedContainer="container:AIKeyboard.xcodeproj"/>'
SCHEME.write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="1600" version="1.7">
  <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES">
    <BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{buildref}</BuildActionEntry></BuildActionEntries>
  </BuildAction>
  <TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES"><Testables/></TestAction>
  <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0">{buildref}</BuildableProductRunnable></LaunchAction>
  <ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"><BuildableProductRunnable runnableDebuggingMode="0">{buildref}</BuildableProductRunnable></ProfileAction>
  <AnalyzeAction buildConfiguration="Debug"/>
  <ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>
''',encoding="utf-8")
print(f"Generated deterministic project: host={len(host_files)+len(shared_files)} Swift files, extension={len(extension_files)+len(shared_files)}, {len(objects)} objects; app embeds KeyboardExtension.appex")
