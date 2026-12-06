#!/usr/bin/perl
# A player's maximum volume (item 267; VolumeCap.pm): held inside Lyrion's own Slim::Player::Client::volume, the one method
# every player's level goes through, so no level over it is ever sent to a player; the slider's top; a phone told.
use strict;
use warnings;
use FindBin;

my ($pass, $fail) = (0, 0);
sub ok { my ($label, $cond) = @_; if ($cond) { $pass++; print "  [PASS] $label\n" } else { $fail++; print "  [FAIL] $label\n" } }

# ---- stand-ins for the Lyrion parts it uses ------------------------------------------------------------------------
my (%plugin, %server, @asked, @told);
my %watch;   # Lyrion's setChange: a pref's watchers, called with ($pref, $new, $client) after a client pref is set
{ package StandIn::Prefs; sub new { my ($c, $h, $o) = @_; bless { h => $h, o => $o }, $c } sub get { $_[0]{h}{ $_[1] } }
  sub set { my ($s, $k, $v) = @_; $s->{h}{$k} = $v; $_->($k, $v, $s->{o}) for $s->{o} ? @{ $watch{$k} || [] } : () }
  sub setChange { my ($s, $f, @p) = @_; push @{ $watch{$_} }, $f for @p }
  sub client { my ($s, $c) = @_; StandIn::Prefs->new($s->{h}{ 'client:' . $c->id } ||= {}, $c) } }
{ package Slim::Utils::Prefs; sub preferences { my $ns = shift; StandIn::Prefs->new($ns eq 'server' ? \%server : \%plugin) } }
{ package Slim::Player::Client;   # Lyrion's own: holds to 100, keeps the level, answers it
  my %players;
  sub new { my ($c, $id) = @_; $players{$id} = bless { id => $id, sent => [] }, $c }
  sub id { $_[0]{id} }
  sub getClient { $players{ $_[0] } }
  sub volume { my ($c, $v) = @_; if (defined $v) { $v = 100 if $v > 100; Slim::Utils::Prefs::preferences('server')->client($c)->set('volume', $v) } Slim::Utils::Prefs::preferences('server')->client($c)->get('volume') } }
{ package StandIn::Squeezebox; our @ISA = ('Slim::Player::Client');   # a player class: SUPER first, then sends what it answers
  sub volume { my $c = shift; my $v = $c->SUPER::volume(@_); push @{ $c->{sent} }, $v if defined $_[0]; $v } }
{ package Slim::Control::Request; sub executeRequest { my ($c, $cmd) = @_; push @asked, [$c->id, @$cmd]; $c->volume($cmd->[2]) if $cmd->[0] eq 'mixer' && $cmd->[1] eq 'volume' } }
{ package Plugins::MallardHelper::Phones; sub isPhonePlayer { ($_[0] // '') =~ /^02:6d:/ ? 1 : 0 } sub limit { push @told, [@_] } }

BEGIN { unshift @INC, sub { my (undef, $f) = @_; return unless $f =~ m{^Plugins/MallardHelper/(VolumeCap\.pm)$}; open(my $fh, '<', "$FindBin::Bin/../MallardHelper/$1") or return; return $fh } }
require Plugins::MallardHelper::VolumeCap;
my $V = 'Plugins::MallardHelper::VolumeCap';

# ---- pure ------------------------------------------------------------------------------------------------------------
ok('the cap from what is kept: 60', $V->can('capOf')->(60) == 60 && $V->can('capOf')->('60') == 60);
ok('…none (100) for nothing, nonsense or over 100', $V->can('capOf')->(undef) == 100 && $V->can('capOf')->('loud') == 100 && $V->can('capOf')->(140) == 100);
ok('a level over the cap is the cap', $V->can('cap')->(80, 60) == 60 && $V->can('cap')->(60, 60) == 60 && $V->can('cap')->(40, 60) == 40);
ok('…a muted level (negative) keeps its sign, its size held', $V->can('cap')->(-80, 60) == -60 && $V->can('cap')->(-40, 60) == -40);
ok('…no cap: untouched', $V->can('cap')->(95, 100) == 95);
my $s = $V->can('scale')->({ value => 75, min => 0, max => 100, step => 1, soft_limit => 100, type => 'number' }, 60);
ok('the slider runs 0 to the cap (max and soft_limit), its value under it', $s->{max} == 60 && $s->{soft_limit} == 60 && $s->{value} == 60 && $s->{min} == 0);
ok('…no cap or no volume: as it was', $V->can('scale')->({ max => 100 }, 100)->{max} == 100 && !defined $V->can('scale')->(undef, 60));

# ---- inside Lyrion ---------------------------------------------------------------------------------------------------
$V->can('init')->();
my $box = StandIn::Squeezebox->new('00:04:20:aa:bb:cc');
$box->volume(90);
ok('no cap kept: Lyrion sets 90', $box->{sent}[-1] == 90);
$V->can('set')->('00:04:20:aa:bb:cc', 60);
ok('a cap of 60 set while at 90: brought down to 60 at once, the screens told (mixer volume 60)', $box->{sent}[-1] == 60 && grep { $_->[1] eq 'mixer' && $_->[3] == 60 } @asked);
$box->volume(85);
ok('any later ask for 85 (Material, Lyrion\'s page, an IR remote…): the player is sent 60', $box->{sent}[-1] == 60);
ok('…and never anything over 60, at any step', !grep { $_ > 60 } @{ $box->{sent} }[1 .. $#{ $box->{sent} }]);
$box->volume(45);
ok('under the cap: as asked', $box->{sent}[-1] == 45);
ok('the cap is kept per player, lower-cased', $plugin{maxVolumes}{'00:04:20:aa:bb:cc'} == 60);
ok('another player: no cap', $V->can('of')->('00:04:20:11:22:33') == 100);
Slim::Utils::Prefs::preferences('server')->client($box)->set('volume', 90);   # Lyrion's mixer while the level is held at 0
ok('the volume pref written past the cap without volume() (Lyrion\'s temporary-silence path): put back to 60', Slim::Utils::Prefs::preferences('server')->client($box)->get('volume') == 60);
Slim::Utils::Prefs::preferences('server')->client($box)->set('volume', 30);
ok('…under it: left as written', Slim::Utils::Prefs::preferences('server')->client($box)->get('volume') == 30);
$V->can('set')->('00:04:20:aa:bb:cc', 100);
$box->volume(85);
ok('cap taken off (100): 85 again', $box->{sent}[-1] == 85 && !exists $plugin{maxVolumes}{'00:04:20:aa:bb:cc'});
$V->can('set')->('02:6d:01:02:03:04', 50);
ok('a phone\'s cap is told to the phone', @told && $told[-1][0] eq '02:6d:01:02:03:04' && $told[-1][1] == 50);

# The plugin's routes, the zone and the phone's channel use it.
my $read = sub { local $/; open(my $fh, '<', "$FindBin::Bin/../MallardHelper/$_[0]") or die; <$fh> };
ok('Plugin.pm wraps Lyrion\'s volume at start', $read->('Plugin.pm') =~ /VolumeCap::init\(\$log\)/);
ok('zone-state: every output\'s slider tops at the cap', $read->('ApiZones.pm') =~ /VolumeCap::scale\(\$o->\{volume\}, Plugins::MallardHelper::VolumeCap::of\(\$id\)\)/);
my $ap = $read->('ApiPlayers.pm');
ok('settings answer max_volume; POST …/max-volume sets it', $ap =~ /\$out->\{max_volume\}/ && $ap =~ /max-volume\$\}, \\&_maxVolume/);
my $ph = $read->('Phones.pm');
ok('a phone\'s channel says its cap as it opens', $ph =~ /_tell\(\$p, \{ cmd => 'limit', max => 0 \+ Plugins::MallardHelper::VolumeCap::of\(\$id\) \}\)/);
ok('…another device\'s volume for a phone is held to it', $ph =~ /PhoneLevel::command\(\$q, \$p->\{level\}, Plugins::MallardHelper::VolumeCap::of\(\$id\)\)/);

print "\n$pass/" . ($pass + $fail) . " maximum volume tests passed.\n";
exit($fail ? 1 : 0);
