#!/usr/bin/perl
# Mallard as one of Lyrion's skins (item 276; LyrionSkin.pm): every Lyrion page the apps open goes through the skin, and
# the server's skin changes only to Mallard and back to the one before it.
use strict;
use warnings;
use FindBin;

my ($pass, $fail) = (0, 0);
sub ok { my ($label, $cond) = @_; if ($cond) { $pass++; print "  [PASS] $label\n" } else { $fail++; print "  [FAIL] $label\n" } }
BEGIN { unshift @INC, sub { my (undef, $f) = @_; return unless $f =~ m{^Plugins/MallardHelper/(.+)$}; open(my $fh, '<', "$FindBin::Bin/../MallardHelper/$1") or return; return $fh } }

# stand-ins for Lyrion's prefs and skin manager
my %server = (skin => 'material');
my %mine;
my %skins = (DEFAULT => 'Default', MATERIAL => 'material', MALLARD => 'Mallard');
{ package Pref; sub new { my ($c, $h) = @_; bless { h => $h }, $c } sub get { $_[0]{h}{$_[1]} } sub set { $_[0]{h}{$_[1]} = $_[2] } }
{ package Slim::Utils::Prefs; sub preferences { $_[0] eq 'server' ? Pref->new(\%server) : Pref->new(\%mine) } }
{ package SkinMgr; sub isaSkin { $skins{ uc($_[1] // '') } } }
{ package Slim::Web::HTTP; sub getSkinManager { bless {}, 'SkinMgr' } }
require Plugins::MallardHelper::LyrionSkin;
my $S = 'Plugins::MallardHelper::LyrionSkin';
my $page = $S->can('page');

ok('Lyrion\'s settings through the skin', $page->('/settings/index.html') eq '/Mallard/settings/index.html');
ok('a plugin\'s settings through the skin', $page->('/plugins/Qobuz/settings/basic.html') eq '/Mallard/plugins/Qobuz/settings/basic.html');
ok('anything else as it is', $page->('/mallard/') eq '/mallard/' && $page->('https://x/settings/') eq 'https://x/settings/' && !defined $page->(undef));
ok('already through the skin: left alone', $page->('/Mallard/settings/index.html') eq '/Mallard/settings/index.html');
my $v = $S->can('rows')->({ menu => { rows => [ { weblink => '/plugins/X/settings.html' }, { weblink => 'https://example.com' }, { title => 'no link' } ] } });
ok('an apps answer\'s weblinks through the skin', $v->{menu}{rows}[0]{weblink} eq '/Mallard/plugins/X/settings.html' && $v->{menu}{rows}[1]{weblink} eq 'https://example.com' && !exists $v->{menu}{rows}[2]{weblink});

my $st = $S->can('state')->();
ok('state: another skin, Mallard offered', $st->{skin} eq 'material' && !${ $st->{mallard} } && ${ $st->{offered} });
my ($done, $now) = $S->can('choose')->(1);
ok('switched on: Mallard is the server\'s skin, the one before kept', $done && $server{skin} eq 'Mallard' && $mine{skinBefore} eq 'material' && ${ $now->{mallard} });
($done) = $S->can('choose')->(1);
ok('on again: nothing changes, the one before still the first', $done && $mine{skinBefore} eq 'material');
($done, $now) = $S->can('choose')->(0);
ok('switched off: the one before comes back', $done && $server{skin} eq 'material' && !${ $now->{mallard} });
($done) = $S->can('choose')->(0);
ok('off again: nothing changes', $done && $server{skin} eq 'material');
$S->can('choose')->(1); delete $skins{MATERIAL};
$S->can('choose')->(0);
ok('the one before since gone: Default comes back', $server{skin} eq 'Default');
delete $skins{MALLARD}; $server{skin} = 'Default';
my ($ok, $why) = $S->can('choose')->(1);
ok('the skin not listed yet (no restart since the update): refused, nothing changed', !$ok && $why =~ /restart/ && $server{skin} eq 'Default');
ok('the state says so', !${ $S->can('state')->()->{offered} });

print "\nlyrionskin.t: $pass passed, $fail failed\n";
exit($fail ? 1 : 0);
