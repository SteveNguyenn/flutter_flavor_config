require 'minitest/autorun'
require 'open3'
require 'tmpdir'
require 'fileutils'

# Values that only arrive through the variant API (no `.env`, map declared after `apply from`)
# get no help from AGP's own defaultConfig check when a build feature is off.
class DisabledFeaturesTest < Minitest::Test
  PLUGIN = ENV['PLUGIN_DIR'] || File.expand_path('../..', __dir__)
  FLUTTER = ENV.fetch('FLUTTER', 'flutter')

  @@root = Dir.mktmpdir('ffc_features')
  @@app = nil
  Minitest.after_run { FileUtils.rm_rf(@@root) }

  def after_teardown
    super
    puts "\n#{name} (#{self.class}) ... #{passed? ? 'ok' : 'FAIL'}"
  end

  def run_in(dir, *cmd)
    Open3.capture2e({ 'ENVFILE' => nil }, *cmd, chdir: dir)
  end

  def sh(dir, *cmd)
    log, status = run_in(dir, *cmd)
    raise "#{cmd.join(' ')}\n#{log.lines.grep_v(/^\s+at /).last(30).join}" unless status.success?
  end

  def app
    @@app ||= begin
      dir = "#{@@root}/probe"
      sh(@@root, FLUTTER, 'create', '--platforms', 'android', '--project-name', 'probe', dir)
      pubspec = File.read("#{dir}/pubspec.yaml")
      pubspec.sub!(/^dependencies:\n/, "dependencies:\n  flutter_flavor_config:\n    path: #{PLUGIN}\n")
      File.write("#{dir}/pubspec.yaml", pubspec)
      if ENV['GRADLE_VERSION']
        wrapper = "#{dir}/android/gradle/wrapper/gradle-wrapper.properties"
        File.write(wrapper, File.read(wrapper).sub(/gradle-[\d.]+-all/, "gradle-#{ENV['GRADLE_VERSION']}-all"))
      end
      File.write("#{dir}/.env.develop", "STAGE=probe-develop\n")
      sh(dir, FLUTTER, 'pub', 'get')
      dir
    end
  end

  def build_with(build_config:, res_values:)
    path = "#{app}/android/app/build.gradle.kts"
    @@original ||= File.read(path)
    head = <<~KTS
      apply(from = project(":flutter_flavor_config").projectDir.path + "/dotenv.gradle")

      extra["envConfigFiles"] = mapOf("developdebug" to ".env.develop")

      android {
          buildFeatures {
              buildConfig = #{build_config}
              resValues = #{res_values}
          }
          flavorDimensions += "default"
          productFlavors {
              create("develop") { dimension = "default" }
          }
    KTS
    File.write(path, @@original.sub("android {\n") { head })
    run_in(app, FLUTTER, 'build', 'apk', '--flavor', 'develop', '--debug')
  end
  @@original = nil

  def test_tc_17_3_variant_only_values_with_res_values_off
    log, status = build_with(build_config: true, res_values: false)
    refute status.success?, 'build should fail instead of dropping the string resources'
    assert_includes log, 'flutter_flavor_config: set android.buildFeatures.resValues = true'
  end

  def test_tc_17_4_variant_only_values_with_build_config_off
    log, status = build_with(build_config: false, res_values: true)
    refute status.success?, 'build should fail instead of dropping the BuildConfig fields'
    assert_includes log, 'flutter_flavor_config: set android.buildFeatures.buildConfig = true'
  end

  def test_tc_17_5_variant_only_values_with_both_on
    log, status = build_with(build_config: true, res_values: true)
    assert status.success?, log
  end
end
