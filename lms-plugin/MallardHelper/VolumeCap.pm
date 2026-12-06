package Plugins::MallardHelper::VolumeCap;

# A PLAYER'S MAXIMUM VOLUME (owner, 6 Dec, item 267: "I want a max volume limiter in mallard. I don't think LMS natively has
# this feature … per device … Max volume (0-100) … If set to 60, then neither the slider or + will allow volume to increase
# past 60. This must never allow volume to increase past its setpoint … This is important and must always work"). Lyrion has
# none: its ceiling is Slim::Player::Client::maxVolume, a constant 100. But every player's volume, whoever asks (Mallard,
# the web page, Material, Lyrion's own pages, an IR remote, an alarm, a synced player's), is set through ONE method,
# Slim::Player::Client::volume — every player class's own volume() calls it first and sends the player the level it
# answers. So the cap is applied THERE, before anything reaches the player: a level over the cap never plays, not even for a
# moment. The screens show the cap as the top of the slider (scale: max and soft_limit), and a phone's player, whose level
# is the phone's own, is told its cap and holds to it on the phone (Phones::limit; Mallard's PhoneVolume).
#   capOf($raw)             the cap, 0–100, from what is stored or asked (100 = none)
#   cap($volume, $max)      [volume] held to [max] (a negative volume is Lyrion's muted level: its size is held)
#   scale($vol, $max)       a zone output's volume object with [max] as its top (and its value under it)
#   of($client|$id)         the cap kept for a player (100 when none)
#   set($id, $n)            keep [n] as [id]'s cap; a player above it now is brought down at once
#   init()                  wraps Slim::Player::Client::volume once, and watches the volume pref
#   held($pref, $v, $client)  the pref's watch: a level written past the cap without volume() is put back to it

use strict;

my ($wrapped, $log);

# ---- pure -----------------------------------------------------------------------------------------------------------
sub capOf {
	my $v = shift;
	return 100 unless defined $v && !ref $v && ('' . $v) =~ /^\s*([0-9]+(?:\.[0-9]*)?)\s*$/;
	my $n = int($1 + 0.5);
	return $n > 100 ? 100 : 0 + $n;
}

sub cap {
	my ($v, $max) = @_;
	return $v unless defined $v && defined $max && $max < 100 && !ref $v && ('' . $v) =~ /^\s*-?[0-9.]+\s*$/;
	return $v < 0 ? ($v < -$max ? -$max : $v) : ($v > $max ? 0 + $max : $v);
}

sub scale {
	my ($vol, $max) = @_;
	return $vol unless ref $vol eq 'HASH' && defined $max && $max < 100;
	my %o = %$vol;
	$o{max} = 0 + $max; $o{soft_limit} = 0 + $max;
	$o{value} = 0 + $max if defined $o{value} && $o{value} > $max;
	return \%o;
}

# ---- kept: one hash of player id → cap, in the plugin's prefs (a player Lyrion hasn't connected yet keeps its cap) -----
sub _prefs { Slim::Utils::Prefs::preferences('plugin.mallardhelper') }
sub _all { my $all = _prefs()->get('maxVolumes'); return ref $all eq 'HASH' ? $all : {} }

sub of {
	my $id = shift;
	$id = eval { $id->id } if ref $id;
	return 100 unless defined $id;
	return capOf(_all()->{ lc $id });
}

sub set {
	my ($id, $n) = @_;
	$n = capOf($n);
	my %all = %{ _all() };
	if ($n >= 100) { delete $all{ lc $id } } else { $all{ lc $id } = 0 + $n }
	_prefs()->set('maxVolumes', \%all);
	$log->info("player $id: maximum volume " . ($n >= 100 ? 'none' : $n)) if $log;
	if (my $c = Slim::Player::Client::getClient($id)) {   # above it now: down at once, the screens told
		my $v = Slim::Utils::Prefs::preferences('server')->client($c)->get('volume');
		if (defined $v && $v > $n) { Slim::Control::Request::executeRequest($c, ['mixer', 'volume', $n]) }
		elsif (defined $v && $v < -$n) { $c->volume(-$n) }
	}
	Plugins::MallardHelper::Phones::limit($id, $n) if Plugins::MallardHelper::Phones::isPhonePlayer($id);
	return $n;
}

# Lyrion's mixer writes the volume PREF alone, without volume(), while a player's volume is held at 0 for a moment
# (Commands.pm mixerCommand, tempVolume 0): a level kept past the cap there is put back to it, so it is never what the
# player gets when it comes back, nor what any screen reads.
sub held {
	my ($pref, $v, $client) = @_;
	return unless ref $client && defined $v && !ref $v;
	my $to = cap($v, eval { of($client) } // 100);
	return if $to == $v;
	$log->info('player ' . $client->id . ": volume $v kept past its maximum, put back to $to") if $log;
	Slim::Utils::Prefs::preferences('server')->client($client)->set('volume', $to);
}

sub init {
	$log = shift;
	return if $wrapped++;
	eval { Slim::Utils::Prefs::preferences('server')->setChange(\&held, 'volume') };
	my $orig = Slim::Player::Client->can('volume') or return;
	no strict 'refs';
	no warnings 'redefine';
	*{'Slim::Player::Client::volume'} = sub {
		my ($client, $v, @rest) = @_;
		if (defined $v) {
			my $to = cap($v, eval { of($client) } // 100);
			if ($to != $v) { $log->info('player ' . $client->id . ": volume $v held to its maximum, $to") if $log; $v = $to }
		}
		return $orig->($client, $v, @rest);
	};
}

1;
