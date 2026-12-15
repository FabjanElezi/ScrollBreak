#!/usr/bin/env python3
"""Generates ScrollBreak.xcodeproj with iOS app + 3 Screen Time extensions,
macOS app + Safari Web Extension + Chrome Native Messaging Host, and ScrollBreakCore SPM dependency.
"""

import hashlib
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PROJ_DIR = os.path.join(ROOT, "ScrollBreak.xcodeproj")


def uid(seed: str) -> str:
    return hashlib.md5(seed.encode("utf-8")).hexdigest()[:24].upper()


class PbxBuilder:
    def __init__(self):
        self.objects = {}
        self.file_refs = {}
        self.groups = {}
        self.build_files = []
        self.frameworks_refs = {}

    def add_file_ref(self, key_seed, path, file_type=None, name=None, source_tree="<group>"):
        fid = uid("FILE:" + key_seed)
        if file_type is None:
            if path.endswith(".swift"):
                file_type = "sourcecode.swift"
            elif path.endswith(".m"):
                file_type = "sourcecode.c.objc"
            elif path.endswith(".h"):
                file_type = "sourcecode.c.h"
            elif path.endswith(".plist"):
                file_type = "text.plist.xml"
            elif path.endswith(".entitlements"):
                file_type = "text.plist.entitlements"
            elif path.endswith(".js"):
                file_type = "sourcecode.javascript"
            elif path.endswith(".html"):
                file_type = "text.html"
            elif path.endswith(".css"):
                file_type = "text.css"
            elif path.endswith(".json"):
                file_type = "text.json"
            elif path.endswith(".xcassets"):
                file_type = "folder.assetcatalog"
            elif path.endswith(".app"):
                file_type = "wrapper.application"
            elif path.endswith(".appex"):
                file_type = "wrapper.app-extension"
            else:
                file_type = "folder"
        entry = {
            "isa": "PBXFileReference",
            "lastKnownFileType": file_type,
            "path": path,
            "sourceTree": source_tree,
        }
        if name:
            entry["name"] = name
        self.objects[fid] = entry
        return fid

    def add_build_file(self, seed, file_ref=None, product_ref=None, settings=None):
        bid = uid("BUILD:" + seed)
        entry = {"isa": "PBXBuildFile"}
        if file_ref:
            entry["fileRef"] = file_ref
        if product_ref:
            entry["productRef"] = product_ref
        if settings:
            entry["settings"] = settings
        self.objects[bid] = entry
        return bid

    def add_group(self, seed, name, children, path=None):
        gid = uid("GROUP:" + seed)
        entry = {
            "isa": "PBXGroup",
            "children": children,
            "sourceTree": "<group>",
        }
        if name:
            entry["name"] = name
        if path:
            entry["path"] = path
        self.objects[gid] = entry
        return gid


def format_pbx_value(val, indent=0):
    pad = "\t" * indent
    if isinstance(val, dict):
        lines = ["{"]
        for k, v in val.items():
            k_str = f'"{k}"' if any(c in k for c in " -./+:@") or k == "" else k
            lines.append(f"{pad}\t{k_str} = {format_pbx_value(v, indent + 1)};")
        lines.append(f"{pad}}}")
        return "\n".join(lines)
    elif isinstance(val, list):
        lines = ["("]
        for item in val:
            lines.append(f"{pad}\t{format_pbx_value(item, indent + 1)},")
        lines.append(f"{pad})")
        return "\n".join(lines)
    elif isinstance(val, bool):
        return "YES" if val else "NO"
    else:
        s = str(val)
        if s == "" or any(c in s for c in " -./+:@$,=()<>"):
            escaped = s.replace('"', '\\"')
            return f'"{escaped}"'
        return s


def build_project():
    b = PbxBuilder()

    # Source file references
    shared_ui_files = [
        "SharedUI/ScrollBreakTheme.swift",
        "SharedUI/LiquidGlassControls.swift",
        "SharedUI/FocusRingView.swift",
        "SharedUI/SessionNotificationManager.swift",
        "SharedUI/FocusHeatmapView.swift",
        "SharedUI/DailyMissionsCard.swift",
        "SharedUI/FocusRitualSheet.swift",
        "SharedUI/ScrollInterventionSheet.swift",
        "SharedUI/ImportMarkdownTasksSheet.swift",
        "SharedUI/CalendarAdvisorCard.swift",
        "SharedIntents/ScrollBreakAppIntents.swift",
        "SharedIntents/ScrollBreakLiveActivityIntents.swift",
    ]
    ios_app_files = [
        "ScrollBreak-iOS/App/ScrollBreakApp.swift",
        "ScrollBreak-iOS/Services/ScreenTimeManager.swift",
        "ScrollBreak-iOS/Services/LiveActivityManager.swift",
        "ScrollBreak-iOS/Services/ScrollBreakStore.swift",
        "ScrollBreak-iOS/Views/RootTabView.swift",
        "ScrollBreak-iOS/Views/DashboardView.swift",
        "ScrollBreak-iOS/Views/FocusSessionView.swift",
        "ScrollBreak-iOS/Views/AppBlockingView.swift",
        "ScrollBreak-iOS/Views/ScheduleView.swift",
        "ScrollBreak-iOS/Views/StatisticsView.swift",
        "ScrollBreak-iOS/Views/SettingsSheetView.swift",
    ]
    widgets_files = [
        "ScrollBreak-iOS/Extensions/Widgets/ScrollBreakWidgetsBundle.swift",
        "ScrollBreak-iOS/Extensions/Widgets/ScrollBreakLiveActivity.swift",
        "ScrollBreak-iOS/Extensions/Widgets/ScrollBreakHomeWidget.swift",
        "SharedIntents/ScrollBreakLiveActivityIntents.swift",
    ]
    shield_cfg_files = [
        "ScrollBreak-iOS/Extensions/ShieldConfiguration/ShieldConfigurationExtension.swift",
    ]
    shield_act_files = [
        "ScrollBreak-iOS/Extensions/ShieldAction/ShieldActionExtension.swift",
    ]
    monitor_files = [
        "ScrollBreak-iOS/Extensions/DeviceActivityMonitor/DeviceActivityMonitorExtension.swift",
    ]
    mac_app_files = [
        "ScrollBreak-Mac/App/ScrollBreakMacApp.swift",
        "ScrollBreak-Mac/Services/BrowserExtensionService.swift",
        "ScrollBreak-Mac/Services/SafariExtensionBridge.m",
        "ScrollBreak-Mac/Services/MacScrollBreakStore.swift",
        "ScrollBreak-Mac/Views/MacRootView.swift",
        "ScrollBreak-Mac/Views/MacDashboardView.swift",
        "ScrollBreak-Mac/Views/MacFocusSessionView.swift",
        "ScrollBreak-Mac/Views/MacWebsiteBlockingView.swift",
        "ScrollBreak-Mac/Views/MacScheduleView.swift",
        "ScrollBreak-Mac/Views/MacStatisticsView.swift",
        "ScrollBreak-Mac/Views/MacSettingsView.swift",
        "ScrollBreak-Mac/Views/MacMenuBarView.swift",
    ]
    safari_ext_files = [
        "ScrollBreak-Mac/Extensions/SafariExtension/SafariWebExtensionHandler.swift",
    ]
    native_host_files = [
        "ScrollBreak-Mac/NativeHost/main.swift",
    ]
    web_ext_resources = [
        "BrowserExtensions/WebExtension/manifest.json",
        "BrowserExtensions/WebExtension/background.js",
        "BrowserExtensions/WebExtension/blocked.html",
        "BrowserExtensions/WebExtension/blocked.js",
        "BrowserExtensions/WebExtension/popup.html",
        "BrowserExtensions/WebExtension/popup.js",
        "BrowserExtensions/WebExtension/styles.css",
        "BrowserExtensions/WebExtension/images",
    ]
    support_files = [
        "ScrollBreak-iOS/Resources/Info.plist",
        "ScrollBreak-iOS/Resources/ScrollBreak.entitlements",
        "ScrollBreak-iOS/Resources/ScrollBreakFree.entitlements",
        "ScrollBreak-iOS/Resources/Assets.xcassets",
        "ScrollBreak-iOS/Extensions/ShieldConfiguration/Info.plist",
        "ScrollBreak-iOS/Extensions/ShieldConfiguration/ShieldConfiguration.entitlements",
        "ScrollBreak-iOS/Extensions/ShieldAction/Info.plist",
        "ScrollBreak-iOS/Extensions/ShieldAction/ShieldAction.entitlements",
        "ScrollBreak-iOS/Extensions/DeviceActivityMonitor/Info.plist",
        "ScrollBreak-iOS/Extensions/DeviceActivityMonitor/DeviceActivityMonitor.entitlements",
        "ScrollBreak-iOS/Extensions/Widgets/Info.plist",
        "ScrollBreak-iOS/Extensions/Widgets/ScrollBreakWidgets.entitlements",
        "ScrollBreak-iOS/Extensions/Widgets/ScrollBreakFreeWidgets.entitlements",
        "ScrollBreak-Mac/Resources/Info.plist",
        "ScrollBreak-Mac/Resources/ScrollBreakMac.entitlements",
        "ScrollBreak-Mac/Resources/Assets.xcassets",
        "ScrollBreak-Mac/Extensions/SafariExtension/Info.plist",
        "ScrollBreak-Mac/Extensions/SafariExtension/SafariExtension.entitlements",
    ]

    frefs = {}
    for p in (shared_ui_files + ios_app_files + widgets_files + shield_cfg_files + shield_act_files +
              monitor_files + mac_app_files + safari_ext_files + native_host_files +
              web_ext_resources + support_files):
        ftype = "folder" if p.endswith("/images") else None
        frefs[p] = b.add_file_ref(p, p, file_type=ftype, name=os.path.basename(p))

    chrome_ext_folder_ref = b.add_file_ref(
        "ChromeExtensionFolder",
        "BrowserExtensions/ChromeExtension",
        file_type="folder",
        name="ChromeExtension",
    )

    # Product references
    prod_ios = b.add_file_ref("PROD:ScrollBreak", "ScrollBreak.app", "wrapper.application", source_tree="BUILT_PRODUCTS_DIR")
    prod_shield_cfg = b.add_file_ref("PROD:ShieldCfg", "ScrollBreakShieldConfiguration.appex", "wrapper.app-extension", source_tree="BUILT_PRODUCTS_DIR")
    prod_shield_act = b.add_file_ref("PROD:ShieldAct", "ScrollBreakShieldAction.appex", "wrapper.app-extension", source_tree="BUILT_PRODUCTS_DIR")
    prod_monitor = b.add_file_ref("PROD:Monitor", "ScrollBreakDeviceActivityMonitor.appex", "wrapper.app-extension", source_tree="BUILT_PRODUCTS_DIR")
    prod_widgets = b.add_file_ref("PROD:Widgets", "ScrollBreakWidgets.appex", "wrapper.app-extension", source_tree="BUILT_PRODUCTS_DIR")
    prod_free = b.add_file_ref("PROD:ScrollBreakFree", "ScrollBreakFree.app", "wrapper.application", source_tree="BUILT_PRODUCTS_DIR")
    prod_free_widgets = b.add_file_ref("PROD:FreeWidgets", "ScrollBreakFreeWidgets.appex", "wrapper.app-extension", source_tree="BUILT_PRODUCTS_DIR")
    prod_mac = b.add_file_ref("PROD:ScrollBreakMac", "ScrollBreakMac.app", "wrapper.application", source_tree="BUILT_PRODUCTS_DIR")
    prod_safari = b.add_file_ref("PROD:SafariExt", "ScrollBreakSafariExtension.appex", "wrapper.app-extension", source_tree="BUILT_PRODUCTS_DIR")
    prod_host = b.add_file_ref("PROD:NativeHost", "ScrollBreakNativeHost", "compiled.mach-o.executable", source_tree="BUILT_PRODUCTS_DIR")

    products_group = b.add_group("Products", "Products", [
        prod_ios, prod_shield_cfg, prod_shield_act, prod_monitor, prod_widgets,
        prod_free, prod_free_widgets,
        prod_mac, prod_safari, prod_host,
    ])

    # Local Swift Package reference
    pkg_ref_id = uid("LOCALPKG:ScrollBreakCore")
    b.objects[pkg_ref_id] = {
        "isa": "XCLocalSwiftPackageReference",
        "relativePath": "Packages/ScrollBreakCore",
    }

    def make_pkg_dep(target_name):
        dep_id = uid("PKGDEP:" + target_name)
        b.objects[dep_id] = {
            "isa": "XCSwiftPackageProductDependency",
            "package": pkg_ref_id,
            "productName": "ScrollBreakCore",
        }
        return dep_id

    # System framework refs
    def sys_fw(name, sdk="System/Library/Frameworks"):
        return b.add_file_ref(f"SYSFW:{name}", f"{sdk}/{name}.framework", "wrapper.framework", name=f"{name}.framework", source_tree="SDKROOT")

    fw_family = sys_fw("FamilyControls")
    fw_managed = sys_fw("ManagedSettings")
    fw_managed_ui = sys_fw("ManagedSettingsUI")
    fw_device = sys_fw("DeviceActivity")
    fw_safari = sys_fw("SafariServices")
    fw_charts = sys_fw("Charts")
    fw_cloudkit = sys_fw("CloudKit")
    fw_activitykit = sys_fw("ActivityKit")
    fw_widgetkit = sys_fw("WidgetKit")
    fw_appintents = sys_fw("AppIntents")

    frameworks_group = b.add_group("Frameworks", "Frameworks", [
        fw_family, fw_managed, fw_managed_ui, fw_device, fw_safari, fw_charts, fw_cloudkit, fw_activitykit, fw_widgetkit, fw_appintents
    ])

    source_group = b.add_group("Sources", "ScrollBreak", list(frefs.values()) + [chrome_ext_folder_ref])
    main_group = b.add_group("Main", None, [source_group, frameworks_group, products_group])

    # Helper to create target
    targets = []

    def add_target(name, product_type, product_name, prod_ref, sources, resources, frameworks, pkg_dep_id, embed_phases, build_settings_common, deps=None):
        tid = uid("TARGET:" + name)
        src_phase = uid("PHASE:SRC:" + name)
        res_phase = uid("PHASE:RES:" + name)
        fw_phase = uid("PHASE:FW:" + name)

        b.objects[src_phase] = {
            "isa": "PBXSourcesBuildPhase",
            "buildActionMask": 2147483647,
            "files": [b.add_build_file(f"{name}:{s}", file_ref=frefs[s]) for s in sources],
            "runOnlyForDeploymentPostprocessing": 0,
        }
        b.objects[res_phase] = {
            "isa": "PBXResourcesBuildPhase",
            "buildActionMask": 2147483647,
            "files": [b.add_build_file(f"{name}:RES:{r}", file_ref=r) for r in resources],
            "runOnlyForDeploymentPostprocessing": 0,
        }
        fw_files = [b.add_build_file(f"{name}:FW:{fw}", file_ref=fw) for fw in frameworks]
        if pkg_dep_id:
            fw_files.append(b.add_build_file(f"{name}:SPM:ScrollBreakCore", product_ref=pkg_dep_id))
        b.objects[fw_phase] = {
            "isa": "PBXFrameworksBuildPhase",
            "buildActionMask": 2147483647,
            "files": fw_files,
            "runOnlyForDeploymentPostprocessing": 0,
        }

        build_phases = [src_phase, fw_phase, res_phase] + embed_phases

        cfg_list_id = uid("CFGLIST:" + name)
        debug_cfg = uid("CFG:Debug:" + name)
        release_cfg = uid("CFG:Release:" + name)

        debug_settings = dict(build_settings_common)
        debug_settings["SWIFT_OPTIMIZATION_LEVEL"] = "-Onone"
        release_settings = dict(build_settings_common)
        release_settings["SWIFT_OPTIMIZATION_LEVEL"] = "-O"

        b.objects[debug_cfg] = {"isa": "XCBuildConfiguration", "buildSettings": debug_settings, "name": "Debug"}
        b.objects[release_cfg] = {"isa": "XCBuildConfiguration", "buildSettings": release_settings, "name": "Release"}
        b.objects[cfg_list_id] = {
            "isa": "XCConfigurationList",
            "buildConfigurations": [debug_cfg, release_cfg],
            "defaultConfigurationIsVisible": 0,
            "defaultConfigurationName": "Release",
        }

        target_obj = {
            "isa": "PBXNativeTarget",
            "buildConfigurationList": cfg_list_id,
            "buildPhases": build_phases,
            "buildRules": [],
            "dependencies": deps or [],
            "name": name,
            "productName": product_name,
            "productReference": prod_ref,
            "productType": product_type,
        }
        if pkg_dep_id:
            target_obj["packageProductDependencies"] = [pkg_dep_id]
        b.objects[tid] = target_obj
        targets.append(tid)
        return tid

    def add_target_dep(from_name, to_tid, to_name):
        proxy_id = uid(f"PROXY:{from_name}->{to_name}")
        dep_id = uid(f"TDEP:{from_name}->{to_name}")
        b.objects[proxy_id] = {
            "isa": "PBXContainerItemProxy",
            "containerPortal": uid("PROJECT"),
            "proxyType": 1,
            "remoteGlobalIDString": to_tid,
            "remoteInfo": to_name,
        }
        b.objects[dep_id] = {
            "isa": "PBXTargetDependency",
            "target": to_tid,
            "targetProxy": proxy_id,
        }
        return dep_id

    def add_copy_phase(seed, name, dst_subpath, dst_subfolder_spec, file_refs, code_sign_on_copy=True):
        pid = uid("COPY:" + seed)
        files = []
        for idx, ref in enumerate(file_refs):
            settings = {"ATTRIBUTES": ["CodeSignOnCopy", "RemoveHeadersOnCopy"]} if code_sign_on_copy else None
            files.append(b.add_build_file(f"COPYFILE:{seed}:{idx}", file_ref=ref, settings=settings))
        b.objects[pid] = {
            "isa": "PBXCopyFilesBuildPhase",
            "buildActionMask": 2147483647,
            "dstPath": dst_subpath,
            "dstSubfolderSpec": dst_subfolder_spec,
            "files": files,
            "name": name,
            "runOnlyForDeploymentPostprocessing": 0,
        }
        return pid

    # 1. iOS Extensions
    common_ios_ext = {
        "CODE_SIGN_STYLE": "Automatic",
        "CURRENT_PROJECT_VERSION": "1",
        "GENERATE_INFOPLIST_FILE": "NO",
        "IPHONEOS_DEPLOYMENT_TARGET": "26.0",
        "MARKETING_VERSION": "1.0",
        "SDKROOT": "iphoneos",
        "SKIP_INSTALL": "YES",
        "SUPPORTED_PLATFORMS": "iphoneos iphonesimulator",
        "SWIFT_VERSION": "6.0",
        "TARGETED_DEVICE_FAMILY": "1",
    }

    tid_shield_cfg = add_target(
        name="ScrollBreakShieldConfiguration",
        product_type="com.apple.product-type.app-extension",
        product_name="ScrollBreakShieldConfiguration",
        prod_ref=prod_shield_cfg,
        sources=shield_cfg_files,
        resources=[],
        frameworks=[fw_managed, fw_managed_ui],
        pkg_dep_id=make_pkg_dep("ScrollBreakShieldConfiguration"),
        embed_phases=[],
        build_settings_common={
            **common_ios_ext,
            "CODE_SIGN_ENTITLEMENTS": "ScrollBreak-iOS/Extensions/ShieldConfiguration/ShieldConfiguration.entitlements",
            "INFOPLIST_FILE": "ScrollBreak-iOS/Extensions/ShieldConfiguration/Info.plist",
            "PRODUCT_BUNDLE_IDENTIFIER": "com.scrollbreak.app.shield-configuration",
            "PRODUCT_NAME": "$(TARGET_NAME)",
        },
    )

    tid_shield_act = add_target(
        name="ScrollBreakShieldAction",
        product_type="com.apple.product-type.app-extension",
        product_name="ScrollBreakShieldAction",
        prod_ref=prod_shield_act,
        sources=shield_act_files,
        resources=[],
        frameworks=[fw_managed],
        pkg_dep_id=make_pkg_dep("ScrollBreakShieldAction"),
        embed_phases=[],
        build_settings_common={
            **common_ios_ext,
            "CODE_SIGN_ENTITLEMENTS": "ScrollBreak-iOS/Extensions/ShieldAction/ShieldAction.entitlements",
            "INFOPLIST_FILE": "ScrollBreak-iOS/Extensions/ShieldAction/Info.plist",
            "PRODUCT_BUNDLE_IDENTIFIER": "com.scrollbreak.app.shield-action",
            "PRODUCT_NAME": "$(TARGET_NAME)",
        },
    )

    tid_monitor = add_target(
        name="ScrollBreakDeviceActivityMonitor",
        product_type="com.apple.product-type.app-extension",
        product_name="ScrollBreakDeviceActivityMonitor",
        prod_ref=prod_monitor,
        sources=monitor_files,
        resources=[],
        frameworks=[fw_device, fw_family, fw_managed],
        pkg_dep_id=make_pkg_dep("ScrollBreakDeviceActivityMonitor"),
        embed_phases=[],
        build_settings_common={
            **common_ios_ext,
            "CODE_SIGN_ENTITLEMENTS": "ScrollBreak-iOS/Extensions/DeviceActivityMonitor/DeviceActivityMonitor.entitlements",
            "INFOPLIST_FILE": "ScrollBreak-iOS/Extensions/DeviceActivityMonitor/Info.plist",
            "PRODUCT_BUNDLE_IDENTIFIER": "com.scrollbreak.app.device-activity-monitor",
            "PRODUCT_NAME": "$(TARGET_NAME)",
        },
    )

    tid_widgets = add_target(
        name="ScrollBreakWidgets",
        product_type="com.apple.product-type.app-extension",
        product_name="ScrollBreakWidgets",
        prod_ref=prod_widgets,
        sources=widgets_files,
        resources=[],
        frameworks=[fw_widgetkit, fw_activitykit, fw_appintents],
        pkg_dep_id=make_pkg_dep("ScrollBreakWidgets"),
        embed_phases=[],
        build_settings_common={
            **common_ios_ext,
            "CODE_SIGN_ENTITLEMENTS": "ScrollBreak-iOS/Extensions/Widgets/ScrollBreakWidgets.entitlements",
            "INFOPLIST_FILE": "ScrollBreak-iOS/Extensions/Widgets/Info.plist",
            "PRODUCT_BUNDLE_IDENTIFIER": "com.scrollbreak.app.widgets",
            "PRODUCT_NAME": "$(TARGET_NAME)",
        },
    )

    # 2. iOS App
    embed_ios_ext = add_copy_phase(
        "EmbedIOSExt",
        "Embed Foundation Extensions",
        "",
        13,
        [prod_shield_cfg, prod_shield_act, prod_monitor, prod_widgets],
        code_sign_on_copy=True,
    )

    tid_ios = add_target(
        name="ScrollBreak",
        product_type="com.apple.product-type.application",
        product_name="ScrollBreak",
        prod_ref=prod_ios,
        sources=ios_app_files + shared_ui_files,
        resources=[frefs["ScrollBreak-iOS/Resources/Assets.xcassets"]],
        frameworks=[fw_family, fw_managed, fw_device, fw_charts, fw_cloudkit, fw_activitykit, fw_widgetkit, fw_appintents],
        pkg_dep_id=make_pkg_dep("ScrollBreak"),
        embed_phases=[embed_ios_ext],
        build_settings_common={
            "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
            "CODE_SIGN_ENTITLEMENTS": "ScrollBreak-iOS/Resources/ScrollBreak.entitlements",
            "CODE_SIGN_STYLE": "Automatic",
            "CURRENT_PROJECT_VERSION": "1",
            "GENERATE_INFOPLIST_FILE": "NO",
            "INFOPLIST_FILE": "ScrollBreak-iOS/Resources/Info.plist",
            "IPHONEOS_DEPLOYMENT_TARGET": "26.0",
            "MARKETING_VERSION": "1.0",
            "PRODUCT_BUNDLE_IDENTIFIER": "com.scrollbreak.app",
            "PRODUCT_NAME": "$(TARGET_NAME)",
            "SDKROOT": "iphoneos",
            "SUPPORTED_PLATFORMS": "iphoneos iphonesimulator",
            "SWIFT_VERSION": "6.0",
            "TARGETED_DEVICE_FAMILY": "1",
        },
        deps=[
            add_target_dep("ScrollBreak", tid_shield_cfg, "ScrollBreakShieldConfiguration"),
            add_target_dep("ScrollBreak", tid_shield_act, "ScrollBreakShieldAction"),
            add_target_dep("ScrollBreak", tid_monitor, "ScrollBreakDeviceActivityMonitor"),
            add_target_dep("ScrollBreak", tid_widgets, "ScrollBreakWidgets"),
        ],
    )

    # 2b. Free Personal Apple ID iOS Target (no paid capabilities required)
    tid_free_widgets = add_target(
        name="ScrollBreakFreeWidgets",
        product_type="com.apple.product-type.app-extension",
        product_name="ScrollBreakFreeWidgets",
        prod_ref=prod_free_widgets,
        sources=widgets_files,
        resources=[],
        frameworks=[fw_widgetkit, fw_activitykit, fw_appintents],
        pkg_dep_id=make_pkg_dep("ScrollBreakFreeWidgets"),
        embed_phases=[],
        build_settings_common={
            **common_ios_ext,
            "CODE_SIGN_ENTITLEMENTS": "ScrollBreak-iOS/Extensions/Widgets/ScrollBreakFreeWidgets.entitlements",
            "DEVELOPMENT_TEAM": "RLG4X5LNZ9",
            "INFOPLIST_FILE": "ScrollBreak-iOS/Extensions/Widgets/Info.plist",
            "PRODUCT_BUNDLE_IDENTIFIER": "com.scrollbreak.free.widgets",
            "PRODUCT_NAME": "$(TARGET_NAME)",
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS": "FREE_PERSONAL_SIGNING",
        },
    )

    embed_free_ext = add_copy_phase(
        "EmbedFreeExt",
        "Embed Foundation Extensions",
        "",
        13,
        [prod_free_widgets],
        code_sign_on_copy=True,
    )

    tid_free = add_target(
        name="ScrollBreakFree",
        product_type="com.apple.product-type.application",
        product_name="ScrollBreakFree",
        prod_ref=prod_free,
        sources=ios_app_files + shared_ui_files,
        resources=[frefs["ScrollBreak-iOS/Resources/Assets.xcassets"]],
        frameworks=[fw_charts, fw_activitykit, fw_widgetkit, fw_appintents],
        pkg_dep_id=make_pkg_dep("ScrollBreakFree"),
        embed_phases=[embed_free_ext],
        build_settings_common={
            "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
            "CODE_SIGN_ENTITLEMENTS": "ScrollBreak-iOS/Resources/ScrollBreakFree.entitlements",
            "CODE_SIGN_STYLE": "Automatic",
            "CURRENT_PROJECT_VERSION": "1",
            "DEVELOPMENT_TEAM": "RLG4X5LNZ9",
            "GENERATE_INFOPLIST_FILE": "NO",
            "INFOPLIST_FILE": "ScrollBreak-iOS/Resources/Info.plist",
            "IPHONEOS_DEPLOYMENT_TARGET": "26.0",
            "MARKETING_VERSION": "1.0",
            "PRODUCT_BUNDLE_IDENTIFIER": "com.scrollbreak.free",
            "PRODUCT_NAME": "$(TARGET_NAME)",
            "SDKROOT": "iphoneos",
            "SUPPORTED_PLATFORMS": "iphoneos iphonesimulator",
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS": "FREE_PERSONAL_SIGNING",
            "SWIFT_VERSION": "6.0",
            "TARGETED_DEVICE_FAMILY": "1",
        },
        deps=[
            add_target_dep("ScrollBreakFree", tid_free_widgets, "ScrollBreakFreeWidgets"),
        ],
    )

    # 3. Mac Safari Web Extension
    tid_safari = add_target(
        name="ScrollBreakSafariExtension",
        product_type="com.apple.product-type.app-extension",
        product_name="ScrollBreakSafariExtension",
        prod_ref=prod_safari,
        sources=safari_ext_files,
        resources=[frefs[r] for r in web_ext_resources],
        frameworks=[fw_safari],
        pkg_dep_id=make_pkg_dep("ScrollBreakSafariExtension"),
        embed_phases=[],
        build_settings_common={
            "CODE_SIGN_ENTITLEMENTS": "ScrollBreak-Mac/Extensions/SafariExtension/SafariExtension.entitlements",
            "CODE_SIGN_STYLE": "Automatic",
            "CURRENT_PROJECT_VERSION": "1",
            "GENERATE_INFOPLIST_FILE": "NO",
            "INFOPLIST_FILE": "ScrollBreak-Mac/Extensions/SafariExtension/Info.plist",
            "MACOSX_DEPLOYMENT_TARGET": "14.0",
            "MARKETING_VERSION": "1.0",
            "PRODUCT_BUNDLE_IDENTIFIER": "com.scrollbreak.mac.safari-extension",
            "PRODUCT_NAME": "$(TARGET_NAME)",
            "SDKROOT": "macosx",
            "SKIP_INSTALL": "YES",
            "SWIFT_VERSION": "6.0",
        },
    )

    # 4. Mac Chrome Native Messaging Host CLI
    tid_host = add_target(
        name="ScrollBreakNativeHost",
        product_type="com.apple.product-type.tool",
        product_name="ScrollBreakNativeHost",
        prod_ref=prod_host,
        sources=native_host_files,
        resources=[],
        frameworks=[],
        pkg_dep_id=make_pkg_dep("ScrollBreakNativeHost"),
        embed_phases=[],
        build_settings_common={
            "CODE_SIGN_STYLE": "Automatic",
            "CURRENT_PROJECT_VERSION": "1",
            "MACOSX_DEPLOYMENT_TARGET": "14.0",
            "MARKETING_VERSION": "1.0",
            "PRODUCT_BUNDLE_IDENTIFIER": "com.scrollbreak.mac.native-host",
            "PRODUCT_NAME": "$(TARGET_NAME)",
            "SDKROOT": "macosx",
            "SKIP_INSTALL": "YES",
            "SWIFT_VERSION": "6.0",
        },
    )

    # 5. Mac App
    embed_mac_safari = add_copy_phase(
        "EmbedMacSafari",
        "Embed Foundation Extensions",
        "",
        13,
        [prod_safari],
        code_sign_on_copy=True,
    )
    embed_mac_host = add_copy_phase(
        "EmbedMacNativeHost",
        "Embed Chrome Native Host",
        "",
        6,  # Executables folder (Contents/MacOS)
        [prod_host],
        code_sign_on_copy=True,
    )

    tid_mac = add_target(
        name="ScrollBreakMac",
        product_type="com.apple.product-type.application",
        product_name="ScrollBreakMac",
        prod_ref=prod_mac,
        sources=mac_app_files + shared_ui_files,
        resources=[frefs["ScrollBreak-Mac/Resources/Assets.xcassets"], chrome_ext_folder_ref],
        frameworks=[fw_safari, fw_charts, fw_cloudkit, fw_appintents],
        pkg_dep_id=make_pkg_dep("ScrollBreakMac"),
        embed_phases=[embed_mac_safari, embed_mac_host],
        build_settings_common={
            "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
            "CODE_SIGN_ENTITLEMENTS": "ScrollBreak-Mac/Resources/ScrollBreakMac.entitlements",
            "CODE_SIGN_STYLE": "Automatic",
            "CURRENT_PROJECT_VERSION": "1",
            "GENERATE_INFOPLIST_FILE": "NO",
            "INFOPLIST_FILE": "ScrollBreak-Mac/Resources/Info.plist",
            "MACOSX_DEPLOYMENT_TARGET": "14.0",
            "MARKETING_VERSION": "1.0",
            "PRODUCT_BUNDLE_IDENTIFIER": "com.scrollbreak.mac",
            "PRODUCT_NAME": "$(TARGET_NAME)",
            "SDKROOT": "macosx",
            "SWIFT_OBJC_BRIDGING_HEADER": "ScrollBreak-Mac/Services/ScrollBreakMac-Bridging-Header.h",
            "SWIFT_VERSION": "6.0",
        },
        deps=[
            add_target_dep("ScrollBreakMac", tid_safari, "ScrollBreakSafariExtension"),
            add_target_dep("ScrollBreakMac", tid_host, "ScrollBreakNativeHost"),
        ],
    )

    # Project-level build configuration
    proj_cfg_list = uid("PROJCFGLIST")
    proj_debug = uid("PROJCFG:Debug")
    proj_release = uid("PROJCFG:Release")
    common_proj = {
        "ALWAYS_SEARCH_USER_PATHS": "NO",
        "CLANG_ENABLE_MODULES": "YES",
        "CLANG_ENABLE_OBJC_ARC": "YES",
        "ENABLE_STRICT_OBJC_MSGSEND": "YES",
        "SWIFT_STRICT_CONCURRENCY": "complete",
    }
    b.objects[proj_debug] = {"isa": "XCBuildConfiguration", "buildSettings": {**common_proj, "DEBUG_INFORMATION_FORMAT": "dwarf", "ONLY_ACTIVE_ARCH": "YES"}, "name": "Debug"}
    b.objects[proj_release] = {"isa": "XCBuildConfiguration", "buildSettings": {**common_proj, "DEBUG_INFORMATION_FORMAT": "dwarf-with-dsym"}, "name": "Release"}
    b.objects[proj_cfg_list] = {
        "isa": "XCConfigurationList",
        "buildConfigurations": [proj_debug, proj_release],
        "defaultConfigurationIsVisible": 0,
        "defaultConfigurationName": "Release",
    }

    b.objects[uid("PROJECT")] = {
        "isa": "PBXProject",
        "attributes": {
            "BuildIndependentTargetsInParallel": 1,
            "LastUpgradeCheck": "2720",
        },
        "buildConfigurationList": proj_cfg_list,
        "compatibilityVersion": "Xcode 14.0",
        "developmentRegion": "en",
        "hasScannedForEncodings": 0,
        "knownRegions": ["en", "Base"],
        "mainGroup": main_group,
        "packageReferences": [pkg_ref_id],
        "productRefGroup": products_group,
        "projectDirPath": "",
        "projectRoot": "",
        "targets": targets,
    }

    os.makedirs(PROJ_DIR, exist_ok=True)
    pbx = {
        "archiveVersion": 1,
        "classes": {},
        "objectVersion": 56,
        "objects": b.objects,
        "rootObject": uid("PROJECT"),
    }

    content = "// !$*UTF8*$!\n" + format_pbx_value(pbx) + "\n"
    with open(os.path.join(PROJ_DIR, "project.pbxproj"), "w", encoding="utf-8") as f:
        f.write(content)

    # Also write shared schemes for ScrollBreak (iOS) and ScrollBreakMac (macOS)
    schemes_dir = os.path.join(PROJ_DIR, "xcshareddata", "xcschemes")
    os.makedirs(schemes_dir, exist_ok=True)
    for scheme_name, tid, prod_name in [
        ("ScrollBreak", tid_ios, "ScrollBreak.app"),
        ("ScrollBreakFree", tid_free, "ScrollBreakFree.app"),
        ("ScrollBreakMac", tid_mac, "ScrollBreakMac.app"),
    ]:
        scheme_xml = f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion = "2720" version = "1.7">
   <BuildAction parallelizeBuildables = "YES" buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry buildForTesting = "YES" buildForRunning = "YES" buildForProfiling = "YES" buildForArchiving = "YES" buildForAnalyzing = "YES">
            <BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{tid}" BuildableName = "{prod_name}" BlueprintName = "{scheme_name}" ReferencedContainer = "container:ScrollBreak.xcodeproj"/>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <LaunchAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle = "0" useCustomWorkingDirectory = "NO" ignoresPersistentStateOnLaunch = "NO" debugDocumentVersioning = "YES" debugServiceExtension = "internal" allowLocationSimulation = "YES">
      <BuildableProductRunnable runnableDebuggingMode = "0">
         <BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{tid}" BuildableName = "{prod_name}" BlueprintName = "{scheme_name}" ReferencedContainer = "container:ScrollBreak.xcodeproj"/>
      </BuildableProductRunnable>
   </LaunchAction>
</Scheme>
"""
        with open(os.path.join(schemes_dir, f"{scheme_name}.xcscheme"), "w", encoding="utf-8") as f:
            f.write(scheme_xml)

    print("Generated ScrollBreak.xcodeproj successfully.")


if __name__ == "__main__":
    build_project()
