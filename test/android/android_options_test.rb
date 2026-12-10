require 'minitest/autorun'
require 'open3'
require 'tmpdir'
require 'fileutils'

# Checks the plugin's Android setup (and the CocoaPods script log) against a throwaway flavored app.
class AndroidOptionsTest < Minitest::Test
  PLUGIN = ENV['PLUGIN_DIR'] || File.expand_path('../..', __dir__)
  FLUTTER = ENV.fetch('FLUTTER', 'flutter')
  ANDROID_SDK = ENV['ANDROID_HOME'] || File.expand_path('~/Library/Android/sdk')

  @@root = Dir.mktmpdir('ffc_android')
  @@app = nil
  @@builds = {}
  Minitest.after_run { FileUtils.rm_rf(@@root) }

  GRADLE_HEAD = <<~KTS
    extra["envConfigFiles"] = mapOf(
        "developdebug" to ".env.develop",
        "developrelease" to ".env.develop",
        "uatrelease" to ".env.uat",
    )

    apply(from = project(":flutter_flavor_config").projectDir.path + "/dotenv.gradle")

    android {
        buildFeatures {
            buildConfig = true
            resValues = true
        }
        flavorDimensions += "default"
        productFlavors {
            create("develop") { dimension = "default" }
            create("uat") { dimension = "default" }
        }
  KTS

  def after_teardown
    super
    puts "\n#{name} (#{self.class}) ... #{passed? ? 'ok' : 'FAIL'}"
  end

  def self.sh(dir, *cmd)
    log, status = Open3.capture2e({ 'ENVFILE' => nil }, *cmd, chdir: dir)
    raise "#{cmd.join(' ')}\n#{log.lines.grep_v(/^\s+at /).last(30).join}" unless status.success?
  end

  def app
    @@app ||= begin
      dir = "#{@@root}/probe"
      self.class.sh(@@root, FLUTTER, 'create', '--platforms', 'android', '--project-name', 'probe', dir)
      pubspec = File.read("#{dir}/pubspec.yaml")
      pubspec.sub!(/^dependencies:\n/, "dependencies:\n  flutter_flavor_config:\n    path: #{PLUGIN}\n")
      File.write("#{dir}/pubspec.yaml", pubspec)
      gradle = "#{dir}/android/app/build.gradle.kts"
      File.write(gradle, File.read(gradle).sub("android {\n", GRADLE_HEAD))
      if ENV['GRADLE_VERSION']
        wrapper = "#{dir}/android/gradle/wrapper/gradle-wrapper.properties"
        File.write(wrapper, File.read(wrapper).sub(/gradle-[\d.]+-all/, "gradle-#{ENV['GRADLE_VERSION']}-all"))
      end
      File.write("#{dir}/.env.develop", "STAGE=probe-develop\nPERCENT=50%\n")
      File.write("#{dir}/.env.uat", "STAGE=probe-uat\nPERCENT=50%\n")
      self.class.sh(dir, FLUTTER, 'pub', 'get')
      dir
    end
  end

  def build(flavor, mode)
    @@builds[[flavor, mode]] ||= begin
      self.class.sh(app, FLUTTER, 'build', 'apk', '--flavor', flavor, "--#{mode}")
      "#{app}/build/app/outputs/flutter-apk/app-#{flavor}-#{mode}.apk"
    end
  end

  def build_config(flavor, mode)
    build(flavor, mode)
    files = Dir.glob("#{app}/build/**/buildConfig/#{flavor}/#{mode}/**/com/example/probe/BuildConfig.java")
    refute_empty files, 'BuildConfig.java not generated'
    File.read(files.first)
  end

  def dex_dump(apk)
    dexdump = Dir.glob("#{ANDROID_SDK}/build-tools/*/dexdump").max
    Dir.mktmpdir do |tmp|
      self.class.sh(tmp, 'unzip', '-q', apk, 'classes*.dex')
      Dir.glob("#{tmp}/classes*.dex").map { |dex| Open3.capture2(dexdump, dex).first }.join.scrub
    end
  end

  def assert_build_config_kept(apk)
    dump = dex_dump(apk)
    section = dump.split(/^Class #\d+/).find { |c| c.include?("'Lcom/example/probe/BuildConfig;'") }
    refute_nil section, 'BuildConfig class was removed by R8'
    assert_match(/name\s+: 'STAGE'/, section)
  end

  def run_pod_script(env_body)
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(["#{dir}/ios", "#{dir}/out"])
      File.write("#{dir}/.env", env_body) if env_body
      log, status = Open3.capture2e({ 'ENVFILE' => nil }, 'ruby', "#{PLUGIN}/ios/Classes/BuildDotenvConfig.rb",
                                    "#{dir}/ios/", "#{dir}/out", chdir: dir)
      assert status.success?, log
      [log, File.read("#{dir}/out/GeneratedDotEnv.m")]
    end
  end

  def test_tc_1_1_pod_script_does_not_log_values
    log, generated = run_pod_script("API_KEY=probe-secret-value\n")
    refute_includes log, 'probe-secret-value'
    assert_includes generated, 'probe-secret-value'
  end

  def test_tc_1_2_pod_script_without_env_file
    _, generated = run_pod_script(nil)
    assert_match(/@\{\s*\}/, generated)
  end

  def test_tc_2_1_manifest_has_no_package_attribute
    refute_match(/\bpackage=/, File.read("#{PLUGIN}/android/src/main/AndroidManifest.xml"))
  end

  def test_tc_2_2_debug_and_release_build
    assert File.exist?(build('develop', 'debug'))
    assert File.exist?(build('uat', 'release'))
  end

  def test_tc_3_1_develop_debug_values
    assert_includes build_config('develop', 'debug'), 'STAGE = "probe-develop"'
  end

  def test_tc_3_2_each_release_variant_gets_its_own_file
    assert_includes build_config('uat', 'release'), 'STAGE = "probe-uat"'
    assert_includes build_config('develop', 'release'), 'STAGE = "probe-develop"'
  end

  def test_tc_3_3_percent_value_is_kept
    assert_includes build_config('uat', 'release'), 'PERCENT = "50%"'
  end

  def test_tc_3_4_no_removed_gradle_apis
    script = File.read("#{PLUGIN}/android/dotenv.gradle")
    refute_includes script, 'whenTaskAdded'
    refute_includes script, 'applicationVariants'
  end

  def res_values(flavor, mode)
    build(flavor, mode)
    variant = "#{flavor}#{mode.capitalize}"
    files = Dir.glob("#{app}/build/**/gradleResValues.xml").select do |f|
      f.include?("/#{flavor}/#{mode}/") || f.include?("/#{variant}/")
    end
    refute_empty files, 'gradleResValues.xml not generated'
    files.map { |f| File.read(f) }.join
  end

  def test_tc_3_5_string_resources_follow_the_variant
    xml = res_values('uat', 'release')
    assert_match(/name="STAGE"[^>]*>probe-uat</, xml)
    assert_match(/name="PERCENT"[^>]*>50\\u0025</, xml)
    assert_match(/name="STAGE"[^>]*>probe-develop</, res_values('develop', 'release'))
  end

  def test_tc_3_6_variant_missing_from_map_builds_without_values
    refute_includes build_config('uat', 'debug'), 'STAGE'
  end

  def generated(root, pattern, flavor, mode)
    files = Dir.glob("#{root}/build/**/#{pattern}").select do |f|
      f.include?("/#{flavor}/#{mode}/") || f.include?("/#{flavor}#{mode.capitalize}/")
    end
    refute_empty files, "#{pattern} not generated for #{flavor} #{mode}"
    files.map { |f| File.read(f) }.join
  end

  # Gradle picks the default env file from the first task, so only the variant API can fix up the second one.
  def test_tc_3_7_two_variants_in_one_gradle_run
    build('develop', 'debug')
    self.class.sh("#{app}/android", './gradlew', ':app:assembleUatRelease', ':app:assembleDevelopRelease')
    assert_includes generated(app, 'BuildConfig.java', 'develop', 'release'), 'STAGE = "probe-develop"'
    assert_match(/name="STAGE"[^>]*>probe-develop</, generated(app, 'gradleResValues.xml', 'develop', 'release'))
  end

  def test_tc_3_8_map_declared_after_apply
    late = "#{@@root}/late"
    FileUtils.cp_r(app, late)
    FileUtils.rm_rf(["#{late}/build", "#{late}/android/.gradle"])
    path = "#{late}/android/app/build.gradle.kts"
    source = File.read(path)
    map = source[/^extra\["envConfigFiles"\] = mapOf\(.*?^\)\n/m]
    refute_nil map
    apply_line = source[/^apply\(from = .*\n/]
    refute_nil apply_line
    File.write(path, source.sub(map, '').sub(apply_line, apply_line + map))
    self.class.sh(late, FLUTTER, 'pub', 'get')
    self.class.sh(late, FLUTTER, 'build', 'apk', '--flavor', 'develop', '--release')
    assert_includes generated(late, 'BuildConfig.java', 'develop', 'release'), 'STAGE = "probe-develop"'
  end

  # A copy of the probe app with one line of its Gradle file replaced.
  def variant_app(name, from, to)
    dir = "#{@@root}/#{name}"
    FileUtils.cp_r(app, dir)
    FileUtils.rm_rf(["#{dir}/build", "#{dir}/android/.gradle"])
    path = "#{dir}/android/app/build.gradle.kts"
    source = File.read(path)
    raise "#{from.inspect} not found in the Gradle file" unless source.include?(from)

    File.write(path, source.sub(from) { to })
    self.class.sh(dir, FLUTTER, 'pub', 'get')
    dir
  end

  def missing_file_app
    entry = %("uatrelease" to ".env.uat",\n)
    @@missing_file_app ||= variant_app('missing', entry, %(#{entry}    "developprofile" to ".env.missing",\n))
  end
  @@missing_file_app = nil

  def test_tc_18_1_selected_env_file_missing_for_unlisted_variant_fails
    dir = variant_app('unlisted', "buildConfig = true\n", "buildConfig = true\n")
    log, status = Open3.capture2e({ 'ENVFILE' => '.env.nope' }, FLUTTER, 'build', 'apk', '--flavor', 'uat', '--debug',
                                  chdir: dir)
    refute status.success?, 'build should fail'
    assert_includes log, "env file '.env.nope' for variant 'uatDebug' was not found"
  end

  def test_tc_18_2_unlisted_variant_without_a_selected_file_builds
    refute_includes build_config('uat', 'debug'), 'STAGE'
  end

  def empty_file_app
    @@empty_file_app ||= begin
      entry = %("uatrelease" to ".env.uat",\n)
      dir = variant_app('empty', entry, %(#{entry}    "developprofile" to ".env.empty",\n))
      File.write("#{dir}/.env.empty", "# nothing yet\n")
      dir
    end
  end
  @@empty_file_app = nil

  def test_tc_19_1_empty_env_file_fails_a_non_debug_variant
    log, status = Open3.capture2e({ 'ENVFILE' => nil }, FLUTTER, 'build', 'apk', '--flavor', 'develop', '--profile',
                                  chdir: empty_file_app)
    refute status.success?, 'build should fail'
    assert_includes log, "env file '.env.empty' for variant 'developProfile' has no variables"
  end

  def test_tc_19_2_debug_variant_of_the_same_app_builds
    self.class.sh(empty_file_app, FLUTTER, 'build', 'apk', '--flavor', 'develop', '--debug')
  end

  def failing_build_log(dir)
    log, status = Open3.capture2e({ 'ENVFILE' => nil }, FLUTTER, 'build', 'apk', '--flavor', 'develop', '--debug', chdir: dir)
    refute status.success?, 'build should fail'
    log
  end

  def test_tc_17_1_disabled_res_values_is_an_error
    assert_includes failing_build_log(variant_app('nores', "resValues = true\n", "resValues = false\n")),
                    'custom resource values, but the feature is disabled'
  end

  def test_tc_17_2_disabled_build_config_is_an_error
    assert_match(/build ?config/i, failing_build_log(variant_app('nobc', "buildConfig = true\n", "buildConfig = false\n")))
  end

  def test_tc_14_1_keep_rule_names_only_the_app
    build('develop', 'release')
    configuration = File.read("#{app}/build/app/outputs/mapping/developRelease/configuration.txt")
    assert_includes configuration, '-keep class com.example.probe.BuildConfig'
    refute_includes configuration, '**.BuildConfig'
  end

  # `clean` deletes every APK, so it runs in its own copy of the app.
  def test_tc_14_2_keep_rule_survives_clean
    dir = variant_app('cleaned', "buildConfig = true\n", "buildConfig = true\n")
    self.class.sh(dir, FLUTTER, 'build', 'apk', '--flavor', 'develop', '--release')
    self.class.sh("#{dir}/android", './gradlew', 'clean', ':app:assembleDevelopRelease')
    configuration = File.read("#{dir}/build/app/outputs/mapping/developRelease/configuration.txt")
    assert_includes configuration, '-keep class com.example.probe.BuildConfig'
  end

  def test_tc_9_1_variant_with_missing_env_file_fails
    log, status = Open3.capture2e({ 'ENVFILE' => nil }, FLUTTER, 'build', 'apk', '--flavor', 'develop', '--profile',
                                  chdir: missing_file_app)
    refute status.success?, 'build should fail'
    assert_includes log, "env file '.env.missing' for variant 'developProfile' was not found"
  end

  def test_tc_9_2_other_variants_still_build
    self.class.sh(missing_file_app, FLUTTER, 'build', 'apk', '--flavor', 'develop', '--debug')
    assert_includes generated(missing_file_app, 'BuildConfig.java', 'develop', 'debug'), 'STAGE = "probe-develop"'
  end

  def run_pod_script_selecting(selected, files)
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(["#{dir}/ios", "#{dir}/out"])
      files.each { |file, body| File.write("#{dir}/#{file}", body) }
      File.write("#{dir}/ios/.envfile", "#{selected}\n")
      log, status = Open3.capture2e({ 'ENVFILE' => nil }, 'ruby', "#{PLUGIN}/ios/Classes/BuildDotenvConfig.rb",
                                    "#{dir}/ios/", "#{dir}/out", chdir: dir)
      output = "#{dir}/out/GeneratedDotEnv.m"
      [log, status, File.exist?(output) ? File.read(output) : nil]
    end
  end

  def test_tc_5_1_missing_selected_env_file_stops_the_build
    log, status, generated_file = run_pod_script_selecting('.env.uat', '.env' => "STAGE=default\n")
    refute status.success?, 'script should fail'
    assert_includes log, '.env.uat'
    assert_nil generated_file
  end

  def test_tc_5_2_existing_selected_env_file_is_used
    log, status, generated_file = run_pod_script_selecting('.env.uat', '.env' => "STAGE=default\n", '.env.uat' => "STAGE=uat\n")
    assert status.success?, log
    assert_includes generated_file, '@"uat"'
  end

  def test_tc_1_3_old_and_new_generated_files_are_ignored
    ignored = File.readlines("#{PLUGIN}/.gitignore", chomp: true)
    assert_includes ignored, 'ios/Classes/GeneratedDotEnv.m'
    assert_includes ignored, 'ios/flutter_flavor_config/Sources/flutter_flavor_config/GeneratedDotEnv.m'
  end

  def test_tc_4_1_release_apk_keeps_build_config
    assert_build_config_kept(build('uat', 'release'))
  end

  def test_tc_4_2_second_release_variant_keeps_build_config
    assert_build_config_kept(build('develop', 'release'))
  end
end
