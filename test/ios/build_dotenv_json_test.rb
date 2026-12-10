require 'json'
require 'minitest/autorun'
require 'open3'
require 'tmpdir'
require 'fileutils'

class BuildDotenvJsonTest < Minitest::Test
  SCRIPT = File.expand_path('../../ios/flutter_flavor_config/Scripts/build_dotenv_json.rb', __dir__)

  def after_teardown
    super
    puts "\n#{name} (#{self.class}) ... #{passed? ? 'ok' : 'FAIL'}"
  end

  # ENVFILE and CONFIGURATION from the developer's shell or CI must not leak into the script.
  def run_script(files, env = {})
    Dir.mktmpdir do |app|
      FileUtils.mkdir_p("#{app}/ios")
      files.each { |name, body| File.write("#{app}/#{name}", body) }
      out = "#{app}/out/flutter_flavor_config.json"
      clean = { 'ENVFILE' => nil, 'CONFIGURATION' => nil }.merge(env)
      log, status = Open3.capture2e(clean, 'ruby', SCRIPT, "#{app}/ios/", out, chdir: app)
      [log, status, File.exist?(out) ? JSON.parse(File.read(out, encoding: 'UTF-8')) : nil]
    end
  end

  def build(files, env = {})
    log, status, json = run_script(files, env)
    assert status.success?, log
    json
  end

  def test_tc_7_1_escapes_match_objective_c
    env = build('.env' => <<~'ENV')
      UNI=Caf\u00e9
      HEX=\xC3\xA9t
      SLASH=a\\b
      LINE=a\nb
    ENV
    assert_equal({ 'UNI' => 'Café', 'HEX' => 'ét', 'SLASH' => 'a\\b', 'LINE' => "a\nb" }, env)
  end

  def test_tc_7_2_unknown_escapes_drop_the_backslash
    assert_equal({ 'A' => 'q1', 'B' => 'u12' }, build('.env' => "A=\\q1\nB=\\u12\n"))
  end

  def test_tc_7_3_gnu_escape_matches_clang
    assert_equal({ 'A' => "\e[0m", 'B' => "\e" }, build('.env' => "A=\\e[0m\nB=\\E\n"))
  end

  def ios_doc
    File.read(File.expand_path('../../doc/IOS.md', __dir__))
  end

  def test_tc_15_1_doc_states_minimum_flutter_for_spm
    assert_includes ios_doc, 'Flutter 3.44'
  end

  def test_tc_16_1_doc_warns_about_secrets
    assert_match(/do not put secrets/i, ios_doc)
  end

  def test_tc_20_1_envfile_naming_the_default_must_exist
    log, status, json = run_script({ 'ios/.envfile' => ".env\n" })
    refute status.success?, log
    assert_nil json
  end

  def test_tc_20_2_env_variable_naming_the_default_must_exist
    log, status, json = run_script({}, 'ENVFILE' => '.env')
    refute status.success?, log
    assert_nil json
  end

  def run_pods_script(configuration)
    script = File.expand_path('../../ios/Classes/BuildDotenvConfig.rb', __dir__)
    Dir.mktmpdir do |app|
      FileUtils.mkdir_p(["#{app}/ios", "#{app}/out"])
      env = { 'ENVFILE' => nil, 'CONFIGURATION' => configuration }
      log, status = Open3.capture2e(env, 'ruby', script, "#{app}/ios/", "#{app}/out", chdir: app)
      output = "#{app}/out/GeneratedDotEnv.m"
      [log, status, File.exist?(output) ? File.read(output) : nil]
    end
  end

  def test_tc_21_1_cocoapods_release_without_variables_fails
    log, status, generated = run_pods_script('Release')
    refute status.success?, log
    assert_nil generated
  end

  def test_tc_21_2_cocoapods_debug_without_variables_builds
    log, status, generated = run_pods_script('Debug')
    assert status.success?, log
    assert_match(/@\{\s*\}/, generated)
  end

  def test_tc_22_1_android_doc_names_agp_8
    doc = File.read(File.expand_path('../../doc/ANDROID.md', __dir__))
    assert_match(/AGP 8[^\n]*buildConfig/, doc)
  end

  def test_tc_23_1_ios_doc_warns_cocoapods_users_too
    common = ios_doc.split('## Swift Package Manager').first.to_s
    after = ios_doc.split('## iOS Advanced Setup').last
    assert_includes common + after, 'With CocoaPods and Swift Package Manager alike, the build stops'
  end

  def test_tc_8_1_release_without_variables_fails
    log, status, json = run_script({}, 'CONFIGURATION' => 'Release')
    refute status.success?, log
    assert_nil json
  end

  def test_tc_8_2_debug_without_variables_only_warns
    assert_equal({}, build({}, 'CONFIGURATION' => 'Debug-develop'))
  end

  def test_tc_12_1_parent_envfile_does_not_leak
    previous = ENV['ENVFILE']
    ENV['ENVFILE'] = '.env.not-there'
    assert_equal({ 'STAGE' => 'default' }, build('.env' => "STAGE=default\n"))
  ensure
    ENV['ENVFILE'] = previous
  end

  def test_tc_13_1_runner_does_not_guess_a_flutter_version
    root = File.expand_path('../..', __dir__)
    %w[test/run_all.sh test/ios/run_tests.sh].each do |runner|
      # Check the text first: a runner without the guard would run this whole suite again.
      assert_includes File.read("#{root}/#{runner}"), 'set FLUTTER', runner
      log, status = Open3.capture2e({ 'FLUTTER' => nil, 'PATH' => '/usr/bin:/bin' }, '/bin/bash', "#{root}/#{runner}")
      refute status.success?, runner
      assert_includes log, 'set FLUTTER', runner
    end
  end

  def test_tc_2_1_writes_values_and_keeps_double_slash
    env = build('.env' => "API_URL=https://a.com\nNAME=\"Hai Ba\"\n")
    assert_equal({ 'API_URL' => 'https://a.com', 'NAME' => 'Hai Ba' }, env)
  end

  def test_tc_2_2_empty_unicode_and_inner_quotes
    env = build('.env' => "EMPTY=\nCITY=Hà Nội\nSAY=say \"hi\" now\n")
    assert_equal({ 'EMPTY' => '', 'CITY' => 'Hà Nội', 'SAY' => 'say "hi" now' }, env)
  end

  def test_tc_2_3_envfile_selects_env
    env = build('.env' => "STAGE=default\n", '.env.uat' => "STAGE=uat\n", 'ios/.envfile' => ".env.uat\n")
    assert_equal({ 'STAGE' => 'uat' }, env)
  end

  def test_tc_2_4_missing_env_writes_empty_object
    assert_equal({}, build({}))
  end

  def test_tc_2_8_selected_env_missing_fails_the_build
    Dir.mktmpdir do |app|
      FileUtils.mkdir_p("#{app}/ios")
      File.write("#{app}/.env", "STAGE=default\n")
      File.write("#{app}/ios/.envfile", ".env.uat\n")
      out = "#{app}/out/flutter_flavor_config.json"
      log, status = Open3.capture2e({ 'ENVFILE' => nil }, 'ruby', SCRIPT, "#{app}/ios/", out, chdir: app)
      refute status.success?, log
      assert_includes log, '.env.uat'
      refute File.exist?(out)
    end
  end

  def test_tc_2_9_comment_only_env_writes_empty_object
    assert_equal({}, build('.env' => "# nothing here\n\n"))
  end
end
