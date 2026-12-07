#!/usr/bin/perl
# A write another site's page sent is refused (item 276a; WriteGuard.pm): Lyrion never checks a plugin's raw route.
use strict;
use warnings;
use FindBin;

my ($pass, $fail) = (0, 0);
sub ok { my ($label, $cond) = @_; if ($cond) { $pass++; print "  [PASS] $label\n" } else { $fail++; print "  [FAIL] $label\n" } }
BEGIN { unshift @INC, sub { my (undef, $f) = @_; return unless $f =~ m{^Plugins/MallardHelper/(.+)$}; open(my $fh, '<', "$FindBin::Bin/../MallardHelper/$1") or return; return $fh } }
require Plugins::MallardHelper::WriteGuard;
my $check = Plugins::MallardHelper::WriteGuard->can('check');
sub req { my ($method, %h) = @_; my %lc = map { (lc($_) => $h{$_}) } keys %h; my $allowed = delete $lc{cors}; my ($ok) = $check->($method, sub { $lc{lc $_[0]} }, $allowed); $ok }

ok('a read always passes, whoever sent it', req('GET', Origin => 'http://evil.example', Host => 'lyrion:9000'));
ok('a form POST from another site (text/plain) is refused', !req('POST', 'Content-Type' => 'text/plain;charset=UTF-8', Origin => 'http://evil.example', Host => 'lyrion:9000'));
ok('a urlencoded form from another site is refused', !req('POST', 'Content-Type' => 'application/x-www-form-urlencoded', Origin => 'https://evil.example', Host => '192.168.1.5:9000'));
ok('a multipart form from another site is refused', !req('POST', 'Content-Type' => 'multipart/form-data; boundary=x', Origin => 'http://evil.example', Host => 'lyrion:9000'));
ok('a body-less POST from another site (no-cors fetch) is refused', !req('POST', Origin => 'http://evil.example', Host => 'lyrion:9000'));
ok('only a Referer from another site: refused', !req('POST', Referer => 'http://evil.example/page', Host => 'lyrion:9000'));
ok('Origin null (a sandboxed page): refused', !req('POST', Origin => 'null', Host => 'lyrion:9000'));
ok('a look-alike host on another port: refused', !req('POST', Origin => 'http://lyrion:8080', Host => 'lyrion:9000'));
ok('X-Requested-With passes (no site can add it without asking)', req('POST', 'X-Requested-With' => 'XMLHttpRequest', Origin => 'http://evil.example', Host => 'lyrion:9000'));
ok('JSON passes (a browser asks Lyrion first)', req('POST', 'Content-Type' => 'application/json', Origin => 'http://evil.example', Host => 'lyrion:9000'));
ok('JSON with a charset passes', req('POST', 'Content-Type' => 'Application/JSON; charset=utf-8', Host => 'lyrion:9000'));
ok('raw bytes (a backup upload) pass', req('POST', 'Content-Type' => 'application/octet-stream', Origin => 'http://lyrion:9000', Host => 'lyrion:9000'));
ok('no Origin and no Referer: not a browser (Mallard, curl) — passes', req('POST', Host => 'lyrion:9000'));
ok('the page\'s own address passes', req('POST', 'Content-Type' => 'text/plain', Origin => 'http://lyrion:9000', Host => 'lyrion:9000'));
ok('port 80 left out of Host is still the same address', req('POST', Origin => 'http://lyrion', Host => 'lyrion') && req('POST', Origin => 'http://lyrion:80', Host => 'lyrion'));
ok('https on 443 with Host lacking the port', req('POST', Origin => 'https://lyrion.example', Host => 'lyrion.example'));
ok('the host compared without case', req('POST', Origin => 'http://LYRION:9000', Host => 'lyrion:9000'));
ok('IPv6 address', req('POST', Origin => 'http://[fd00::5]:9000', Host => '[fd00::5]:9000') && !req('POST', Origin => 'http://[fd00::6]:9000', Host => '[fd00::5]:9000'));
ok('a Referer from the page itself passes', req('POST', Referer => 'http://lyrion:9000/mallard/', Host => 'lyrion:9000'));
ok('an origin in Lyrion\'s corsAllowedHosts passes', req('POST', Origin => 'http://dash.home:8123', Host => 'lyrion:9000', cors => 'http://other, http://dash.home:8123/'));
ok('an origin not in corsAllowedHosts is refused', !req('POST', Origin => 'http://evil.example', Host => 'lyrion:9000', cors => 'http://dash.home:8123'));
ok('DELETE from another site without a type is refused too', !req('DELETE', Origin => 'http://evil.example', Host => 'lyrion:9000'));
my (undef, $why) = $check->('POST', sub { { origin => 'http://evil.example', host => 'lyrion:9000', 'content-type' => 'text/plain' }->{lc $_[0]} }, undef);
ok('the reason names the type and both addresses', $why =~ /text\/plain/ && $why =~ /evil\.example:80/ && $why =~ /lyrion:9000/);

print "\nwriteguard.t: $pass passed, $fail failed\n";
exit($fail ? 1 : 0);
