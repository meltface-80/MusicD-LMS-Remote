#!/usr/bin/perl
# A phone player's volume from another device (item 260; PhoneLevel.pm): the phone's report says its own level (null when
# fixed), the zone shows it, and an /api/volume body becomes the phone's "volume" command with the level expected after it.
use strict;
use warnings;
use FindBin;
use JSON::PP ();

my ($pass, $fail) = (0, 0);
sub ok { my ($label, $cond) = @_; if ($cond) { $pass++; print "  [PASS] $label\n" } else { $fail++; print "  [FAIL] $label\n" } }
BEGIN { unshift @INC, sub { my (undef, $f) = @_; return unless $f =~ m{^Plugins/MallardHelper/(.+)$}; open(my $fh, '<', "$FindBin::Bin/../MallardHelper/$1") or return; return $fh } }
require Plugins::MallardHelper::PhoneLevel;
my $L = 'Plugins::MallardHelper::PhoneLevel';

my $r = $L->can('reported')->({ ev => 'pos', volume => 30.4, muted => JSON::PP::false });
ok('a report with its level: 30, not muted', $r && $r->{level} == 30 && !$r->{muted});
$r = $L->can('reported')->({ volume => undef, muted => JSON::PP::true });
ok('null: a level that can\'t be changed (a fixed DAC), muted', $r && !defined $r->{level} && $r->{muted});
ok('no volume in the report: nothing said', !defined $L->can('reported')->({ ev => 'pos' }));
ok('out of range is held to 0–100', $L->can('reported')->({ volume => 140 })->{level} == 100);

my ($ev, $to) = $L->can('command')->({ value => '42.6' }, { level => 30 });
ok('a value: { volume, value 43 }, 43 after', $ev->{cmd} eq 'volume' && $ev->{value} == 43 && $to == 43);
($ev, $to) = $L->can('command')->({ relative => -5 }, { level => 30 });
ok('a step from a known level: relative -5, 25 after', $ev->{relative} == -5 && $to == 25);
($ev, $to) = $L->can('command')->({ relative => 5 }, undef);
ok('a step from an unknown level: sent, nothing expected', $ev->{relative} == 5 && !defined $to);
($ev) = $L->can('command')->({ mute => JSON::PP::true }, { level => 30 });
ok('mute', ${ $ev->{mute} } == 1);
ok('a bad body: nothing', !$L->can('command')->({ value => 'loud' }) && !$L->can('command')->({}));

my $o = $L->can('output')->({ level => 30, muted => 0 });
ok('the zone output\'s volume, as Lyrion\'s players show it', $o->{value} == 30 && $o->{max} == 100 && $o->{type} eq 'number');
ok('fixed or unknown: no slider', !defined $L->can('output')->({ level => undef }) && !defined $L->can('output')->(undef));
ok('a number in JSON, never text', JSON::PP->new->canonical->encode($o) =~ /"value":30\b/);

# Held to the player's maximum volume (item 267).
($ev, $to) = $L->can('command')->({ value => 80 }, { level => 30 }, 60);
ok('a value over the maximum: sent as the maximum', $ev->{value} == 60 && $to == 60);
($ev, $to) = $L->can('command')->({ relative => 5 }, { level => 58 }, 60);
ok('a step past it from a known level: sent as the level, the maximum', !exists $ev->{relative} && $ev->{value} == 60 && $to == 60);
($ev, $to) = $L->can('command')->({ relative => -5 }, { level => 58 }, 60);
ok('…a step down: as asked (53)', $ev->{value} == 53);
($ev) = $L->can('command')->({ value => 80 }, { level => 30 }, 100);
ok('no maximum: 80', $ev->{value} == 80);

# Lyrion's volume and the phone's, one level while Volume control is Variable (item 266).
my $ly = $L->can('lyrion');
ok('Lyrion\'s volume: 40, not muted', $ly->(40, 0)->{level} == 40 && !$ly->(40, 0)->{muted});
ok('…negative (an older Lyrion\'s mute) or the mute pref: muted at the level', $ly->(-40, 0)->{level} == 40 && $ly->(-40, 0)->{muted} && $ly->(40, 1)->{muted});
my $tp = $L->can('toPhone');
ok('Lyrion moved to 40, the phone at 30: the phone is told 40', $tp->({ level => 40, muted => 0 }, { level => 30, muted => 0 })->{value} == 40);
ok('…the phone already at 40 (its own level written back): nothing sent', !defined $tp->({ level => 40, muted => 0 }, { level => 40, muted => 0 }));
ok('…muted in Lyrion: the phone is muted', ${ $tp->({ level => 40, muted => 1 }, { level => 40, muted => 0 })->{mute} } == 1);
ok('…the phone\'s level not known yet: Lyrion\'s sent', $tp->({ level => 25, muted => 0 }, undef)->{value} == 25);
my $tl = $L->can('toLyrion');
ok('the phone says 47, Lyrion 40: Lyrion set to 47', $tl->({ level => 47, muted => 0 }, { level => 40, muted => 0 }, undef, 100) == 47);
ok('…Lyrion says 47 already: nothing', !defined $tl->({ level => 47 }, { level => 47, muted => 0 }, undef, 100));
ok('…within QUIET of a change from Lyrion: not written back (the report may be older)', !defined $tl->({ level => 30 }, { level => 50, muted => 0 }, 100 + $L->can('QUIET')->(), 101));
ok('…after it: written back', $tl->({ level => 30 }, { level => 50, muted => 0 }, 103, 103) == 30);
ok('…a fixed phone (no level): Lyrion left alone', !defined $tl->({ level => undef }, { level => 50, muted => 0 }, undef, 100));

# The plugin never sets a phone's Volume control or level when it starts the player (item 266).
my $ph = do { local $/; open(my $fh, '<', "$FindBin::Bin/../MallardHelper/Phones.pm") or die; <$fh> };
my ($up) = $ph =~ /(sub _up \{.*?\n\})/s;
ok('_up sets no digitalVolumeControl and no mixer volume', $up && $up !~ /digitalVolumeControl/ && $up !~ /'mixer'/);
ok('Lyrion\'s volume changes are followed', $ph =~ /Request::subscribe\(\\&_mixer, \[\['mixer'\], \[qw\(volume muting\)\]\]\)/);
ok('…only while Variable, both ways', ($ph =~ /sub _mixer \{.*?return unless _variable\(\$c\);/s) && ($ph =~ /sub _follow \{.*?return unless _variable\(\$c\);/s));

print "\n$pass/" . ($pass + $fail) . " phone volume tests passed.\n";
exit($fail ? 1 : 0);
