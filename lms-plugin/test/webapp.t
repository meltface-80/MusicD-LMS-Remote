#!/usr/bin/perl
# Where the plugin's web pages live (WebApp.pm, bug-list item 298 step 5): /mallard/ is the MALLARD SKIN (Lyrion serves
# HTML/mallard/ there as a skin, so WebApp claims nothing under it), the web app as it was is /mallard-app/, and the
# page's root paths (/app.js, /icons/…, /display, /shelf) are as before. The API's /mallard/api/ and /api/ are Api.pm's.
use strict;
use warnings;
use FindBin;
binmode STDOUT, ':utf8';

my ($pass, $fail) = (0, 0);
sub ok { my ($label, $cond) = @_; if ($cond) { $pass++; print "  [PASS] $label\n" } else { $fail++; print "  [FAIL] $label\n" } }

my @raw;
BEGIN {
	unshift @INC, sub { my (undef, $f) = @_; return unless $f =~ m{^Plugins/MallardHelper/(.+)$}; open(my $fh, '<', "$FindBin::Bin/../MallardHelper/$1") or return; return $fh };
}
package Slim::Web::Pages; sub addRawFunction { push @raw, $_[1] }
package main;
require Plugins::MallardHelper::WebApp;
$INC{'Plugins/MallardHelper/WebApp.pm'} = "$FindBin::Bin/../MallardHelper/WebApp.pm";   # its web/ is found beside it
Plugins::MallardHelper::WebApp::init();
ok('one handler registered', @raw == 1);
my $re = $raw[0] || qr/(?!)/;
my $claims = sub { $_[0] =~ $re ? 1 : 0 };

ok("/mallard-app/ is the web app's", $claims->('/mallard-app/') && Plugins::MallardHelper::WebApp::fileFor('/mallard-app/') eq 'index.html');
ok('/mallard-app (no slash) is answered, to be sent on', $claims->('/mallard-app'));
ok("a file under /mallard-app/ is the page's own", $claims->('/mallard-app/app.js') && Plugins::MallardHelper::WebApp::fileFor('/mallard-app/app.js') eq 'app.js');
ok('the root paths stay: /app.js, /icons/, /display, /shelf', $claims->('/app.js') && $claims->('/icons/icon-192.png') && $claims->('/display') && $claims->('/shelf'));
for my $p ('/mallard', '/mallard/', '/mallard/index.html', '/mallard/html/js/material.min.js', '/mallard/svg/release', '/mallard/customactions.json', '/mallard/material.webmanifest') {
	ok("$p is left to the skin", !$claims->($p));
}
ok('/mallard/api/ is left to the API', !$claims->('/mallard/api/status'));
ok("Lyrion's own root is never taken", !$claims->('/') && !$claims->('/index.html'));
my $page = Plugins::MallardHelper::WebApp::dress('index.html', '<html><head><title>x</title></head></html>');
ok("each page's home is /mallard-app/", $page =~ m{<meta name="mallard-home" content="/mallard-app/">});
my $man = Plugins::MallardHelper::WebApp::dress('manifest.webmanifest', '{"id": "/", "start_url": "/", "scope": "/"}');
ok('the installed app opens /mallard-app/', $man eq '{"id": "/mallard-app/", "start_url": "/mallard-app/", "scope": "/mallard-app/"}');

print "\n$pass/" . ($pass + $fail) . " web app tests passed.\n";
exit($fail ? 1 : 0);
