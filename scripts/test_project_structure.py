#!/usr/bin/env python3
"""Independent offline structural check of the generated Xcode project.

This parses OpenStep syntax and validates source membership, target graph and
plist declarations. It cannot certify Xcode compilation, linking or signing.
"""
from pathlib import Path
import json, plistlib, re, xml.etree.ElementTree as ET

root = Path(__file__).resolve().parent.parent
project_path = root / "AIKeyboard.xcodeproj/project.pbxproj"
src = project_path.read_text()
pat = re.compile(r'\s+|//[^\n]*|/\*.*?\*/|"(?:\\.|[^"\\])*"|[{}()=;,]|[^\s{}()=;,"/]+',re.S)
tokens=[];pos=0
while pos<len(src):
    m=pat.match(src,pos)
    if m is None: raise ValueError(f"Invalid OpenStep token at {pos}")
    token=m.group();pos=m.end()
    if token.isspace() or token.startswith("//") or token.startswith("/*"):continue
    tokens.append(token)
i=0
def take():
    global i
    if i>=len(tokens): raise ValueError("Unexpected end")
    t=tokens[i];i+=1;return t
def expect(want):
    got=take()
    if got!=want:raise ValueError(f"Expected {want}, got {got}")
def atom(t): return json.loads(t) if t.startswith('"') else t
def parse():
    t=take()
    if t=="{":
        result={}
        while tokens[i]!="}":
            k=atom(take());expect("=");v=parse();expect(";")
            assert k not in result,f"Duplicate key {k}"
            result[k]=v
        expect("}");return result
    if t=="(":
        result=[]
        while tokens[i]!=")":
            result.append(parse())
            if tokens[i]==",":expect(",")
            elif tokens[i]!=")":raise ValueError("Missing list comma")
        expect(")");return result
    if t in ("}",")",";",",","="):raise ValueError("Unexpected punctuation")
    return atom(t)

p=parse()
assert i==len(tokens)
objects=p["objects"]
for guid in objects: assert re.fullmatch("[0-9A-F]{24}",guid),guid
def object_of(guid,isa):
    o=objects[guid]
    assert o["isa"]==isa,(guid,o["isa"],isa)
    return o
pr=object_of(p["rootObject"],"PBXProject")
targets={objects[t]["name"]:(t,object_of(t,"PBXNativeTarget")) for t in pr["targets"]}
assert set(targets)=={"AIKeyboard","KeyboardExtension"}
hostid,host=targets["AIKeyboard"];extid,ext=targets["KeyboardExtension"]
assert host["productType"]=="com.apple.product-type.application"
assert ext["productType"]=="com.apple.product-type.app-extension"
assert object_of(host["productReference"],"PBXFileReference")["path"]=="AIKeyboard.app"
assert object_of(ext["productReference"],"PBXFileReference")["path"]=="KeyboardExtension.appex"
assert len(host["dependencies"])==1
dep=object_of(host["dependencies"][0],"PBXTargetDependency")
assert dep["target"]==extid
proxy=object_of(dep["targetProxy"],"PBXContainerItemProxy")
assert proxy["containerPortal"]==p["rootObject"] and proxy["remoteGlobalIDString"]==extid
def phase(target,isa):
    hits=[object_of(x,isa) for x in target["buildPhases"] if objects[x]["isa"]==isa]
    assert len(hits)==1
    return hits[0]
copy=phase(host,"PBXCopyFilesBuildPhase")
assert copy["dstSubfolderSpec"]=="13" and len(copy["files"])==1
assert object_of(copy["files"][0],"PBXBuildFile")["fileRef"]==ext["productReference"]
for name,target in [("AIKeyboard",host),("KeyboardExtension",ext)]:
    sources=phase(target,"PBXSourcesBuildPhase")
    paths=[object_of(object_of(x,"PBXBuildFile")["fileRef"],"PBXFileReference")["path"] for x in sources["files"]]
    actual={x.relative_to(root).as_posix() for folder in (name,"Shared") for x in (root/folder).rglob("*.swift")}
    assert set(paths)==actual and len(paths)==len(actual),(name,set(paths)^actual)
    resources=phase(target,"PBXResourcesBuildPhase")
    files=[object_of(object_of(x,"PBXBuildFile")["fileRef"],"PBXFileReference")["path"] for x in resources["files"]]
    assert name+"/PrivacyInfo.xcprivacy" in files
    for path in paths+files:assert (root/path).exists(),path
    configs=object_of(target["buildConfigurationList"],"XCConfigurationList")["buildConfigurations"]
    assert len(configs)==2
    bundle="com.rivalic.aikeyboard"+(".KeyboardExtension" if name=="KeyboardExtension" else "")
    for c in configs:
        settings=object_of(c,"XCBuildConfiguration")["buildSettings"]
        assert settings["PRODUCT_BUNDLE_IDENTIFIER"]==bundle
        assert settings["INFOPLIST_FILE"]==name+"/Info.plist"
        assert "CODE_SIGN_ENTITLEMENTS" not in settings
        assert settings["SKIP_INSTALL"]==("YES" if name=="KeyboardExtension" else "NO")
        if name=="KeyboardExtension":assert settings["APPLICATION_EXTENSION_API_ONLY"]=="YES"
    info=plistlib.loads((root/name/"Info.plist").read_bytes())
    assert info["CFBundleIdentifier"]=="$(PRODUCT_BUNDLE_IDENTIFIER)"
    assert info["AppGroupIdentifier"]=="$(APP_GROUP_IDENTIFIER)"
    assert info["CFBundleShortVersionString"]=="$(MARKETING_VERSION)"
    assert info["CFBundleVersion"]=="$(CURRENT_PROJECT_VERSION)"
    manifest=plistlib.loads((root/name/"PrivacyInfo.xcprivacy").read_bytes())
    assert manifest["NSPrivacyTracking"] is False
    assert set(manifest["NSPrivacyAccessedAPITypes"][0]["NSPrivacyAccessedAPITypeReasons"])=={"CA92.1","1C8F.1"}
    if name=="KeyboardExtension":
        ns=info["NSExtension"]
        assert ns["NSExtensionPointIdentifier"]=="com.apple.keyboard-service"
        assert ns["NSExtensionPrincipalClass"]=="$(PRODUCT_MODULE_NAME).KeyboardViewController"
        assert ns["NSExtensionAttributes"]["RequestsOpenAccess"] is True
    print(f"PASS {name}: {len(paths)} Swift sources and {len(files)} resources, identifiers and plist")
for config_id in object_of(pr["buildConfigurationList"],"XCConfigurationList")["buildConfigurations"]:
    cfg=object_of(config_id,"XCBuildConfiguration")["buildSettings"]
    assert cfg["IPHONEOS_DEPLOYMENT_TARGET"]=="15.0"
    assert cfg["SWIFT_VERSION"]=="5.0"
    assert cfg["APP_GROUP_IDENTIFIER"]=="group.com.rivalic.aikeyboard.shared"
tree=ET.parse(root/"AIKeyboard.xcodeproj/xcshareddata/xcschemes/AIKeyboard.xcscheme")
ref=tree.find("./BuildAction/BuildActionEntries/BuildActionEntry/BuildableReference")
assert ref is not None and ref.get("BlueprintIdentifier")==hostid
assert ref.get("BuildableName")=="AIKeyboard.app"
entitlement=plistlib.loads((root/"Config/SharedAppGroup.entitlements").read_bytes())
assert entitlement["com.apple.security.application-groups"]==["$(APP_GROUP_IDENTIFIER)"]
print("PASS OpenStep syntax, two-target dependency and embedded extension, shared scheme, optional entitlements and privacy manifests")
