## ovpn-key: key management for OpenVPN [![Gem Version](https://badge.fury.io/rb/ovpn-key.svg)](http://badge.fury.io/rb/ovpn-key)

This utility is designed as [easy-rsa](https://github.com/OpenVPN/easy-rsa) replacement suitable for one exact use case.

It's basically a wrapper around OpenSSL API to:
* create a self-signed CA
* create client and server certificates and pack them to ZIP files along with the OpenVPN config
* revoke the certificates
* create a DH keyfile (note: discouraged to use in modern OpenVPN configurations)

It supports encrypting `.key` files with a passphrase (there is an option to disable that).

It can be used with a non-self signed CA, just place your `ca.key` and `ca.crt` in the keys directory and skip the `--ca` step.

It can be used to manage a non-OpenVPN CA, in that case `--zip` and `--static` steps will be useless, but all others will work.

OpenVPN static keys are supported partially, as they should be used for `tls-auth`/`tls-crypt` only.
Please note that they are not encrypted regardless of `--nopass` option.

### Installation

1. Get [Ruby](https://www.ruby-lang.org/en/documentation/installation/)
2. Run `gem install ovpn-key`

### Usage

1. `ovpn-key --init`
2. edit `ovpn-key.yml`
3. `ovpn-key --ca [--dh]`
4. `ovpn-key --server --nopass`
5. `ovpn-key --client somebody [--nopass]`
6. `ovpn-key --revoke somebody`
7. `ovpn-key --static` (generates `ta.key`)
8. add a file with `.ovpn` extension to the directory  
   it should contain every setting except for `cert` and `key`
9. `ovpn-key --zip somebody-else [--nopass]`

### Configuration

It's just a single simple YAML file named [`ovpn-key.yml`](https://github.com/chillum/ovpn-key/blob/master/defaults/ovpn-key.yml).

ovpn-key also processes `~/.ovpn-key.yml` file, for now it has only one possible setting:
```yaml
cd: ~/some/path
```

This setting is used as a default directory if:
1. current directory does not have `ovpn-key.yml`
2. `--init` is not specified

If you specify the default directory, you don't need to travel to it every time you want to launch `ovpn-key`, i.e. you can use it from your home directory or any other, as long as requirements above are met.

### CA variants supported

We still support the old RSA mode, but it's not recommended to use in new configurations,
NIST curves are recommended if you're starting afresh at the moment, unless you have a very legacy deployment.

1. OpenVPN 2.4+ support NIST curves
2. RHEL 8+ supports NIST curves
3. Ubuntu 20+ supports NIST curves

Thus, we expect all current and even some EOL systems to support NIST curves that we use by default.

Example configurations:

#### NIST P-384, default since v1.0
```yaml
key_type: secp384r1
digest:   SHA384
```

#### NIST P-521, probably an overkill
```yaml
key_type: secp521r1
digest:   SHA512
```

#### NIST P-256, the fastest
```yaml
key_type: secp256r1
digest:   SHA256
```

#### ed25519, least compatible
```yaml
key_type: ed25519
#digest:   not used
```

#### RSA 3K, a compromise if you still require RSA
```yaml
#key_type: # commented out
digest:   SHA256
key_size: 3072
```

#### RSA 4K, the slowest
```yaml
#key_type: # commented out
digest:   SHA384
key_size: 4096
```

Note: your configuration might still use the 2K RSA, this will work, but we recommend to phase out those deployments,
as they're currently under NIST baseline.

### Mixed mode

You can start your CA as RSA and generate newer keys in ECC.

Uncomment the `key_type` before you need the ECC key and that's it.
