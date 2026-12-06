package Plugins::MallardHelper::PhoneLevel;

# A PHONE PLAYER'S VOLUME FROM ANOTHER DEVICE (owner, 6 Dec, item 260: "volume control from my Nothing phone's Android app
# doesn't control the FiiO R7 app's volume for the R7's internal DAC"). A phone's player is fixed at 100% in Lyrion and its
# volume is the phone's own (Android's media volume, or its USB DAC's level), so a slider on another device moved Lyrion's
# volume, which the phone never hears (the relay ignores audg), and the zone showed no volume at all. Now the phone says
# its level with every report (`volume` 0–100, null when it can't be changed; `muted`), /api/zone-state shows that level
# for its zone, and /api/volume for its zone is sent to the phone over its event channel ({ cmd: "volume", value |
# relative | mute }), which sets it — Mallard's PhoneRelay "volume" (core RelayCommand). Pure: Phones.pm keeps the level.
#   reported($report)         { level => 0–100 | undef (fixed), muted } when the report says it, else undef
#   command($q, $known, $max) ({ cmd => 'volume', … }, the level expected after it | undef) for an /api/volume body, never
#                             over the player's maximum [max] (item 267: a step from a known level goes as the level); () bad
#   output($known)            the zone output's volume object (lib/zonesview.js's shape), undef when fixed or unknown
# LYRION'S OWN VOLUME AND THE PHONE'S, ONE LEVEL (owner, 6 Dec, item 266: "I want the plugin updates/app updates to stop
# changing the settings for volume control … I want another app to be able to control another app's volume"). The plugin
# no longer sets a phone's player to Fixed at 100% (or its level) when it starts it: Volume control is the owner's, in
# Lyrion. Set to Variable, Lyrion's volume IS the phone's: a change from any of Lyrion's remotes (Material, its web page)
# goes to the phone as above, and the phone's own level (its buttons, Mallard) is written back as Lyrion's. Fixed: Lyrion
# leaves the phone's level alone, and the phone's own buttons and Mallard still set it.
#   lyrion($volume, $mute)    { level, muted } for Lyrion's volume pref (negative = muted, as older Lyrions keep it) + mute
#   toPhone($lyr, $known)     the /api/volume body that brings the phone to Lyrion's level, undef when it is there already
#   toLyrion($known, $lyr, $quietUntil, $now)   the level Lyrion is set to so it says the phone's, undef when it does
#                             already, the phone's level is unknown or fixed, or a change from Lyrion is still on its way
#   QUIET                     how long after a change from Lyrion the phone's reports aren't written back (they may be older)

use strict;

sub _num { my $v = shift; return defined $v && !ref $v && "$v" =~ /^\s*[-+]?(?:\d+\.?\d*|\.\d+)\s*$/ ? 0 + $v : undef }
sub _round { my $v = shift; my $r = $v < 0 ? -int(-$v + 0.5) : int($v + 0.5); return $r }
sub _true { my $v = shift; return ref $v ? ($$v ? 1 : 0) : ($v && "$v" ne 'false' ? 1 : 0) }

sub reported {
	my $r = shift;
	return undef unless ref $r eq 'HASH' && exists $r->{volume};
	my $n = _num($r->{volume});
	return { level => (defined $n ? _cap(_round($n)) : undef), muted => _true($r->{muted}) };
}

sub _cap { my $v = shift; $v < 0 ? 0 : $v > 100 ? 100 : $v }

sub command {
	my ($q, $known, $max) = @_;
	$max = 100 unless defined $max && $max < 100;
	my $was = $known && defined $known->{level} ? $known->{level} : undef;
	if (exists $q->{mute}) { return ({ cmd => 'volume', mute => (_true($q->{mute}) ? \1 : \0) }, $was) }
	if (exists $q->{value}) {
		my $n = _num($q->{value}); return () unless defined $n;
		my $to = _cap(_round($n)); $to = $max if $to > $max;
		return ({ cmd => 'volume', value => 0 + $to }, $to);
	}
	if (exists $q->{relative}) {
		my $n = _num($q->{relative}); return () unless defined $n;
		my $d = _round($n);
		if (defined $was && $max < 100) { my $to = _cap($was + $d); $to = $max if $to > $max; return ({ cmd => 'volume', value => 0 + $to }, $to) }
		return ({ cmd => 'volume', relative => 0 + $d }, defined $was ? _cap($was + $d) : undef);
	}
	return ();
}

use constant QUIET => 3;

sub lyrion {
	my ($vol, $mute) = @_;
	my $n = _num($vol); return undef unless defined $n;
	return { level => _cap(_round($n < 0 ? -$n : $n)), muted => ($n < 0 || _true($mute)) ? 1 : 0 };
}

sub toPhone {
	my ($lyr, $known) = @_;
	return undef unless $lyr;
	my $has = $known && defined $known->{level};
	return { mute => ($lyr->{muted} ? \1 : \0) } if $has && ($known->{muted} ? 1 : 0) != $lyr->{muted};
	return undef if $has && $known->{level} == $lyr->{level};
	return { value => 0 + $lyr->{level} };
}

sub toLyrion {
	my ($known, $lyr, $quietUntil, $now) = @_;
	return undef unless $known && defined $known->{level};
	return undef if defined $quietUntil && $now < $quietUntil;
	return undef if $lyr && $lyr->{level} == $known->{level};
	return 0 + $known->{level};
}

sub output {
	my $known = shift;
	return undef unless $known && defined $known->{level};
	return { value => 0 + $known->{level}, min => 0, max => 100, step => 1, soft_limit => 100, type => 'number' };
}

1;
