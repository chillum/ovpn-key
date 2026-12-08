# frozen_string_literal: true

def check_name(arg, name)
  abort "ERROR: provide a name for the certificate, e.g: --#{arg} alice" unless name
end

def check_crt(filename)
  %w[key crt].each {|ext|
    abort "#{filename}.#{ext} already exists, aborting" if File.exist? "#{filename}.#{ext}"
  }
end

def check_ca
  return if File.exist?('ca.crt') && File.exist?('ca.key')

  abort "ERROR: no `ca.crt` or `ca.key`. Run `#{File.basename $PROGRAM_NAME} --ca` first."
end

def usage(error)
  abort "ERROR: #{error}\nSee `#{File.basename $PROGRAM_NAME} -h` for usage"
end

def validate_setting(config, settings, key, type)
  return unless settings[key]
  return if settings[key].is_a? type

  type = type.to_s.downcase
  article = type.match?(/\A[aeiou]/) ? 'an' : 'a'

  abort "ERROR parsing #{config}: `#{key}` should be #{article} #{type}"
end

def exe(cmd)
  out, status = Open3.capture2e(cmd)
  return if status.success?

  abort("ERROR: #{cmd} returned #{status.exitstatus}\n#{out}")
rescue Errno::ENOENT
  abort("ERROR: #{cmd.split.first} not found")
end

def passphrase(no_pass, cert_name)
  return if no_pass

  begin
    passphrase = ask_password(cert_name)
  rescue Interrupt, SystemExit
    abort_on_interrupted
  end
  passphrase
end

def abort_on_interrupted
  abort "\nInterrupted, aborting!"
end

def ask_password(name)
  password = ''
  loop do
    print "Enter password for #{name}.key: "
    password = $stdin.noecho(&:gets).chomp
    puts # trailing newline
    break unless password.empty?
  end
  password
end

def unencrypt_ca_key(pass = '')
  begin
    OpenSSL::PKey.read File.read('ca.key'), pass
  rescue OpenSSL::PKey::PKeyError
    # this means pass is wrong, so ask for it
    OpenSSL::PKey.read File.read('ca.key'), ask_password('ca')
  end
rescue OpenSSL::PKey::PKeyError
  retry
end

def gen_and_sign(type, certname, password)
  gen_key(certname, password)
  sign_key(type, certname, password)
  create_crl
rescue Interrupt, SystemExit
  cleanup certname # clean up the key if it wasn't signed due to user's interrupt
  abort_on_interrupted
end

def gen_key(certname, password)
  key = if internal_digest?
          OpenSSL::PKey.generate_key(KEY_TYPE)
        elsif KEY_TYPE
          OpenSSL::PKey::EC.generate(KEY_TYPE)
        else
          OpenSSL::PKey::RSA.new(KEY_SIZE)
        end
  File.write("#{certname}.key",
             password ? key.private_to_pem(OpenSSL::Cipher.new(ENCRYPT), password) : key.private_to_pem)
end

# type is one of: 'ca', 'server', 'client'
def sign_key(type, cn, password)
  certname = type == 'ca' ? 'ca' : cn
  key = OpenSSL::PKey.read File.read("#{certname}.key"), password
  serial = new_serial
  cert = gen_cert(type, cn, key, serial)

  ca_key = type == 'ca' ? key : unencrypt_ca_key
  cert.sign ca_key, digest

  File.write(SERIAL_FILE, serial)
  File.write("#{certname}.crt", cert.to_pem)
end

def gen_cert(type, cn, key, serial)
  cert = basic_cert(type, cn)
  cert.public_key = key
  cert.serial = serial

  customize_cert(type, cert)
end

def basic_cert(type, cn)
  cert = OpenSSL::X509::Certificate.new

  cert.version = 2
  cert.subject = OpenSSL::X509::Name.new([['CN', cn]] + REQ.to_a)
  cert.issuer = OpenSSL::X509::Name.new([['CN', CN_CA]] + REQ.to_a)
  cert.not_before = Time.now
  cert.not_after = time_after_days(EXPIRE[type])

  cert
end

def time_after_days(days)
  Time.now + (days * 86_400) # days to seconds
end

# rubocop:disable-next Metrics/AbcSize, Metrics/MethodLength
def customize_cert(type, cert)
  ef = OpenSSL::X509::ExtensionFactory.new nil, cert
  ef.issuer_certificate = type == 'ca' ? cert : OpenSSL::X509::Certificate.new(File.read('ca.crt'))

  cert.add_extension ef.create_extension('subjectKeyIdentifier', 'hash')
  cert.add_extension ef.create_extension('authorityKeyIdentifier', 'keyid,issuer:always')
  cert.add_extension ef.create_extension('basicConstraints', type == 'ca' ? 'critical,CA:true' : 'CA:false')

  case type
  when 'ca'
    cert.add_extension ef.create_extension('keyUsage', 'cRLSign,keyCertSign')
  when 'server'
    cert.add_extension ef.create_extension('keyUsage', if KEY_TYPE
                                                         'digitalSignature'
                                                       else
                                                         'keyEncipherment,digitalSignature'
                                                       end)
    cert.add_extension ef.create_extension('extendedKeyUsage', 'serverAuth')
  when 'client'
    cert.add_extension ef.create_extension('keyUsage', 'digitalSignature')
    cert.add_extension ef.create_extension('extendedKeyUsage', 'clientAuth')
  end
  cert
end

# rubocop:disable-next Metrics/AbcSize,Metrics/MethodLength
def revoke(certname)
  create_crl
  crl = OpenSSL::X509::CRL.new(File.read(CRL_FILE))

  begin
    cert = OpenSSL::X509::Certificate.new(File.read("#{certname}.crt"))
  rescue Errno::ENOENT
    abort "#{certname}.crt doesn't exist, aborting"
  end
  revoke = OpenSSL::X509::Revoked.new.tap {|rev|
    rev.serial = cert.serial
    rev.time = Time.now
  }
  crl.next_update = time_after_days(EXPIRE['crl'])
  crl.add_revoked(revoke)
  update_crl(crl, '')
  cleanup certname
end

def cleanup(certname)
  %w[crt key].each {|ext|
    begin
      File.delete "#{certname}.#{ext}"
    rescue Errno::ENOENT
      next
    end
  }
end

# rubocop:disable-next Metrics/MethodLength
def create_crl
  return if File.exist? CRL_FILE

  ca_pass = ''
  begin
    begin
      OpenSSL::PKey.read File.read('ca.key'), ca_pass
    rescue OpenSSL::PKey::PKeyError
      ca_pass = ask_password('ca')
    end
  rescue OpenSSL::PKey::PKeyError
    retry
  end
  gen_crl(ca_pass)
end

def gen_crl(ca_pass)
  return if File.exist? CRL_FILE

  crl = OpenSSL::X509::CRL.new
  crl.issuer = OpenSSL::X509::Name.new([['CN', CN_CA]] + REQ.to_a)
  update_crl(crl, ca_pass)

  warn "Created file: #{CRL_FILE}"
end

def update_crl(crl, ca_pass)
  ca_key = unencrypt_ca_key(ca_pass)
  crl.last_update = Time.now
  crl.next_update = time_after_days(EXPIRE['crl'])
  crl.sign(ca_key, digest)
  File.write(CRL_FILE, crl.to_pem)
end

def digest
  return unless DIGEST

  OpenSSL::Digest.new(DIGEST)
end

def new_serial
  File.read(SERIAL_FILE).to_i + 1
rescue Errno::ENOENT
  warn "Created file: #{SERIAL_FILE}"
  1
end

def create_dir(name)
  return if Dir.exist? name

  FileUtils.mkdir_p name
  warn "Created directory: #{name}"
end

def internal_digest?
  KEY_TYPE&.casecmp?('ed25519') || KEY_TYPE&.casecmp?('ml-dsa-87')
end
