require 'json'
require 'minitest/autorun'
require 'open3'
require 'tmpdir'
require 'fileutils'
require 'securerandom'

# Builds a throwaway Flutter app against this plugin for the iOS simulator.
class IosBuildTest < Minitest::Test
  PLUGIN = File.expand_path('../..', __dir__)
  FLUTTER = ENV.fetch('FLUTTER', 'flutter')
  VALUE = "https://probe-#{SecureRandom.hex(4)}.example.com"
  RUN_SCRIPT = '"$SRCROOT"/Flutter/ephemeral/Packages/.packages/flutter_flavor_config*/Scripts/build_dotenv_json.rb ' \
               '"$SRCROOT/" "$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH/flutter_flavor_config.json"'

  @@root = Dir.mktmpdir('ffc_ios')
  @@apps = {}
  Minitest.after_run { FileUtils.rm_rf(@@root) unless ENV['KEEP_APPS'] }

  def self.sh(dir, *cmd)
    log, status = Open3.capture2e({ 'LANG' => 'en_US.UTF-8', 'ENVFILE' => nil }, *cmd, chdir: dir)
    raise "#{cmd.join(' ')}\n#{log.lines.last(40).join}" unless status.success?
  end

  # CocoaPods writes its generated source into the plugin folder, so build against a throwaway copy.
  # The folder name must stay `flutter_flavor_config*` for the Run Script glob.
  def self.plugin_copy
    @@plugin_copy ||= begin
      copy = "#{@@root}/flutter_flavor_config"
      FileUtils.mkdir_p(copy)
      %w[ios lib pubspec.yaml].each { |entry| FileUtils.cp_r("#{PLUGIN}/#{entry}", copy) }
      FileUtils.rm_f(Dir.glob("#{copy}/**/GeneratedDotEnv.m"))
      copy
    end
  end
  @@plugin_copy = nil

  def after_teardown
    super
    puts "\n#{name} (#{self.class}) ... #{passed? ? 'ok' : 'FAIL'}"
  end

  def app(spm:, run_script:)
    @@apps[[spm, run_script]] ||= begin
      name = "probe_#{spm ? 'spm' : 'pods'}_#{run_script ? 'script' : 'plain'}"
      dir = "#{@@root}/#{name}"
      FileUtils.rm_rf(dir)
      self.class.sh(@@root, FLUTTER, 'create', '--platforms', 'ios', '--project-name', name, dir)
      pubspec = File.read("#{dir}/pubspec.yaml")
      pubspec.sub!(/^dependencies:\n/, "dependencies:\n  flutter_flavor_config:\n    path: #{self.class.plugin_copy}\n")
      pubspec.sub!(/^flutter:\n/, "flutter:\n  config:\n    enable-swift-package-manager: #{spm}\n")
      File.write("#{dir}/pubspec.yaml", pubspec)
      File.write("#{dir}/.env", "API_URL=#{VALUE}\n")
      File.write("#{dir}/lib/main.dart", MAIN_DART)
      FileUtils.rm_rf("#{dir}/test")
      self.class.sh(dir, FLUTTER, 'pub', 'get')
      add_run_script(dir) if run_script
      self.class.sh(dir, FLUTTER, 'build', 'ios', '--simulator', '--debug')
      dir
    end
  end

  def add_run_script(dir)
    path = "#{dir}/ios/Runner.xcodeproj/project.pbxproj"
    project = File.read(path)
    id = 'FFC000000000000000000001'
    phase = <<~PHASE
      \t\t#{id} /* Flavor config */ = {
      \t\t\tisa = PBXShellScriptBuildPhase;
      \t\t\talwaysOutOfDate = 1;
      \t\t\tbuildActionMask = 2147483647;
      \t\t\tfiles = (
      \t\t\t);
      \t\t\tname = "Flavor config";
      \t\t\trunOnlyForDeploymentPostprocessing = 0;
      \t\t\tshellPath = /bin/sh;
      \t\t\tshellScript = #{RUN_SCRIPT.to_json};
      \t\t};
    PHASE
    project.sub!("/* Begin PBXShellScriptBuildPhase section */\n") { |m| m + phase }
    project.sub!(%r{^(\s+)\w+ /\* Thin Binary \*/,\n}) { |m| "#{m}#{Regexp.last_match(1)}#{id} /* Flavor config */,\n" }
    File.write(path, project)
  end

  def bundle(dir)
    "#{dir}/build/ios/iphonesimulator/Runner.app"
  end

  def json_file(dir)
    "#{bundle(dir)}/flutter_flavor_config.json"
  end

  def compiled_in?(dir)
    Dir.glob("#{bundle(dir)}/**/*").any? do |file|
      File.file?(file) && !file.include?('flutter_assets') && File.binread(file).include?(VALUE)
    end
  end

  def test_tc_1_1_spm_build_without_podfile
    dir = app(spm: true, run_script: true)
    refute File.exist?("#{dir}/ios/Podfile"), 'Podfile should not be generated'
    manifest = File.read("#{dir}/ios/Flutter/ephemeral/Packages/FlutterGeneratedPluginSwiftPackage/Package.swift")
    assert_includes manifest, 'flutter_flavor_config'
  end

  def test_tc_1_2_spm_build_without_run_script
    dir = app(spm: true, run_script: false)
    assert File.directory?(bundle(dir))
    refute File.exist?(json_file(dir))
  end

  def test_tc_2_5_spm_bundle_contains_json
    dir = app(spm: true, run_script: true)
    assert_equal({ 'API_URL' => VALUE }, JSON.parse(File.read(json_file(dir))))
  end

  def test_tc_2_10_swift_code_reads_values
    dir = app(spm: true, run_script: true)
    path = "#{dir}/ios/Runner/AppDelegate.swift"
    File.write(path, patch_app_delegate(File.read(path)))
    self.class.sh(dir, FLUTTER, 'build', 'ios', '--simulator', '--debug')
  end

  # Raises when the Flutter template changes, so the Swift check cannot pass without calling the plugin.
  def patch_app_delegate(source)
    patched = source.dup
    [["import UIKit\n", "import UIKit\nimport flutter_flavor_config\n"],
     ['    return super.application', "    NSLog(\"%@\", FlutterFlavorConfigPlugin.env(for: \"API_URL\") ?? \"\")\n    return super.application"]].each do |anchor, replacement|
      raise "AppDelegate.swift has no #{anchor.strip.inspect}" unless patched.sub!(anchor) { replacement }
    end
    patched
  end

  def test_tc_11_1_unknown_app_delegate_is_an_error
    assert_raises(RuntimeError) { patch_app_delegate("class AppDelegate {}\n") }
  end

  def simctl(*args)
    out, status = Open3.capture2e('xcrun', 'simctl', *args)
    assert status.success?, "simctl #{args.join(' ')}\n#{out}"
    out.strip
  end

  def test_tc_10_1_dart_reads_values_at_runtime
    assert_includes simctl('list', 'devices', 'booted'), '(Booted)', 'boot an iOS simulator first'
    dir = app(spm: true, run_script: true)
    id = Open3.capture2('/usr/libexec/PlistBuddy', '-c', 'Print :CFBundleIdentifier', "#{bundle(dir)}/Info.plist").first.strip
    simctl('install', 'booted', bundle(dir))
    begin
      simctl('launch', 'booted', id)
      result = "#{simctl('get_app_container', 'booted', id, 'data')}/tmp/ffc.json"
      60.times { File.size?(result) ? break : sleep(0.5) }
      assert File.size?(result), 'app did not report its variables'
      assert_equal({ 'API_URL' => VALUE }, JSON.parse(File.read(result)))
    ensure
      Open3.capture2e('xcrun', 'simctl', 'uninstall', 'booted', id)
    end
  end

  def test_tc_3_1_cocoapods_compiles_values_in
    dir = app(spm: false, run_script: false)
    assert File.exist?("#{dir}/ios/Podfile")
    assert compiled_in?(dir), 'value not found in app binaries'
  end

  def test_tc_3_2_cocoapods_needs_no_json_file
    dir = app(spm: false, run_script: false)
    refute File.exist?(json_file(dir))
    assert compiled_in?(dir)
  end

  MAIN_DART = <<~DART
    import 'dart:convert';
    import 'dart:io';

    import 'package:flutter/material.dart';
    import 'package:flutter_flavor_config/flutter_flavor_config.dart';

    Future<void> main() async {
      WidgetsFlutterBinding.ensureInitialized();
      await FlutterFlavorConfig.loadEnvVariables();
      File('${Directory.systemTemp.path}/ffc.json')
          .writeAsStringSync(jsonEncode(FlutterFlavorConfig.variables));
      runApp(MaterialApp(
        home: Scaffold(
          body: Center(child: Text('variables: ${FlutterFlavorConfig.variables}')),
        ),
      ));
    }
  DART
end
