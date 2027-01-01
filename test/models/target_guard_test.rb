require "test_helper"

class TargetGuardTest < ActiveSupport::TestCase
  test "refuses private, loopback, link-local and reserved addresses" do
    %w[10.1.2.3 172.16.0.1 192.168.1.1 127.0.0.1 169.254.169.254 100.64.0.1 0.0.0.0 224.0.0.1
       ::1 :: fc00::1 fd12::1 fe80::1 ::ffff:127.0.0.1 ::ffff:10.0.0.1].each do |address|
      assert TargetGuard.blocked?(address), "#{address} should be blocked"
    end
  end

  test "checks the IPv4 address inside a NAT64 or 6to4 address" do
    # 64:ff9b::a00:5 is 10.0.0.5 through a NAT64 gateway, 2002:7f00:1:: is 127.0.0.1 in 6to4.
    %w[64:ff9b::a00:5 64:ff9b::10.0.0.5 64:ff9b::7f00:1 64:ff9b::a9fe:a9fe 64:ff9b::c0a8:101
       2002:7f00:1:: 2002:a00:5::1 2002:c0a8:101:1::1].each do |address|
      assert TargetGuard.blocked?(address), "#{address} should be blocked"
    end
    # The same prefixes around public IPv4 addresses, as DNS64 gives them for an IPv4-only site.
    %w[64:ff9b::5db8:d70e 64:ff9b::8.8.8.8 2002:808:808::1].each do |address|
      assert_not TargetGuard.blocked?(address), "#{address} should be allowed"
    end
  end

  test "refuses IPv4-compatible, site-local and local-use NAT64 addresses" do
    %w[::7f00:1 ::a00:5 fec0::1 64:ff9b:1::a00:5].each do |address|
      assert TargetGuard.blocked?(address), "#{address} should be blocked"
    end
  end

  test "refuses documentation, discard, dummy, SRv6 and IETF protocol addresses" do
    # IANA lists each of these ranges as not globally reachable.
    %w[192.0.2.10 192.88.99.1 198.51.100.7 203.0.113.9 100::1 100:0:0:1::5 2001::1 2001:db8::1
       3fff::1 5f00::1].each do |address|
      assert TargetGuard.blocked?(address), "#{address} should be blocked"
    end
  end

  test "accepts public addresses" do
    %w[93.184.215.14 8.8.8.8 2606:4700::1111].each do |address|
      assert_not TargetGuard.blocked?(address), "#{address} should be allowed"
    end
  end

  test "resolve! refuses a host name that resolves to a private address" do
    error = assert_raises(TargetGuard::Refused) { TargetGuard.resolve!("intranet.example.com") }
    assert_equal "intranet.example.com resolves to 10.0.0.5, a private or reserved address", error.message
  end

  test "resolve! refuses an IP literal without a DNS lookup" do
    assert_raises(TargetGuard::Refused) { TargetGuard.resolve!("127.0.0.1") }
  end

  test "resolve! refuses a host that does not resolve" do
    error = assert_raises(TargetGuard::Refused) { TargetGuard.resolve!("nowhere.example.com") }
    assert_equal "nowhere.example.com does not resolve", error.message
  end

  test "resolve! returns the addresses of a public host" do
    assert_equal [ "93.184.215.14" ], TargetGuard.resolve!("example.com")
  end

  test "ALLOW_PRIVATE_TARGETS lets private addresses through" do
    with_private_targets_allowed do
      assert_equal [ "10.0.0.5" ], TargetGuard.resolve!("intranet.example.com")
      assert_equal [ "127.0.0.1" ], TargetGuard.resolve!("127.0.0.1")
    end
  end
end
