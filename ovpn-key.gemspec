# frozen_string_literal: true

require 'rake'
require_relative 'lib/version'

Gem::Specification.new do |s|
  s.name         = 'ovpn-key'
  s.version      = VERSION
  s.summary      = 'An easy-to-use PKI tool with secure defaults and automatic key encryption'
  s.description = <<~DESC
    ovpn-key is a modern, easy-to-use alternative to Easy-RSA for managing
    OpenVPN PKI.

    It provides sensible security defaults and streamlined workflows for
    creating certificate authorities, issuing and revoking certificates,
    and managing keys and certificates.

    Unlike tools that shell out to the openssl command-line utility,
    ovpn-key uses the OpenSSL API directly through Ruby bindings.
  DESC
  s.homepage     = 'https://github.com/chillum/ovpn-key'
  s.license      = 'Apache-2.0'
  s.author       = 'Vasily Korytov'
  s.email        = 'v.korytov@outlook.com'
  s.metadata     = { 'rubygems_mfa_required' => 'true' }
  s.files        = FileList[%w[NOTICE README.md lib/version.rb lib/functions.rb defaults/* defaults/meta/*]]
  s.executables << 'ovpn-key'
  s.add_dependency 'rubyzip', '~> 3.0'
  s.required_ruby_version = '>= 3.0'
end
