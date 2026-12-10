#!/usr/bin/env ruby
# frozen_string_literal: true

# Usage: build_dotenv_json.rb <app ios directory> <output json file>

require 'fileutils'
require 'json'
require_relative '../../Classes/ReadDotEnv'

envs_root = File.join(ARGV[0], '')
output = ARGV[1]

dotenv, = read_dot_env(envs_root)

SIMPLE_ESCAPES = {
  'a' => "\a", 'b' => "\b", 'e' => "\e", 'E' => "\e", 'f' => "\f", 'n' => "\n", 'r' => "\r", 't' => "\t", 'v' => "\v"
}.freeze

# Values come back escaped for an Objective-C string literal; decode them the way the compiler does
# so both builds read the same text. \x and octal escapes are bytes, hence the binary string.
def unescape(value)
  decoded = value.b.gsub(/\\(u\h{4}|U\h{8}|x\h{1,2}|[0-7]{1,3}|.)/n) do
    escape = Regexp.last_match(1)
    case escape
    when /\A[uU]\h/n then [escape[1..].to_i(16)].pack('U').b
    when /\Ax\h/n then escape[1..].to_i(16).chr
    when /\A[0-7]/n then (escape.to_i(8) & 0xFF).chr
    else SIMPLE_ESCAPES.fetch(escape, escape)
    end
  end
  decoded.force_encoding(Encoding::UTF_8).scrub
end

env = dotenv.transform_values { |value| unescape(value.chomp) }

require_variables(env)

FileUtils.mkdir_p(File.dirname(output))
File.write(output, JSON.generate(env))
