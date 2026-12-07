package Plugins::MallardHelper::LyrionPrefs;

# LYRION'S OWN SETTINGS, DRAWN BY THE APPS (bug-list item 276e; the owner: "a dedicated skin with a native approach to
# LMS core server", as Material is). The common settings of a player and of Lyrion's library, read and written straight
# through Lyrion's prefs (Slim::Utils::Prefs, as its own settings pages do: Lyrion's change handlers run, and its
# `prefset` notification goes out), in LYRION'S OWN WORDS in the server's language (Slim::Utils::Strings: the very tokens
# its settings pages print). The table below is the only list: both apps draw whatever it answers, so neither carries a
# copy of a setting, a word or a range. Everything else stays on Lyrion's own pages (Settings → LMS server).
#   GET  /mallard/api/lms/prefs?player=<id>    { player: { id, name } | null, sections: [{ id, title, items: [item] }] }
#   POST /mallard/api/lms/prefs { key, player, value }   the one setting changed: { item } as it reads back, or 400/404
# An item: { key, scope (player|server), kind (choice|text), label, note, value, choices: [{ value, label }], after }
#   — `after` says when Lyrion acts on it: "rescan", its next scan; "wipe", AT ONCE, by clearing its library and scanning
#   everything again (Slim::Utils::Prefs: groupdiscs and ignoredarticles send `wipecache` on change unless the pref
#   dontTriggerScanOnPrefChange is set, when it is "rescan"). A "wipe" is written only with `confirm` (else 409, { confirm:
#   1 }): both apps ask first. Every number is offered as choices (Lyrion's own
#   ranges), so an app never builds a range of its own. A player's setting is offered only when that player has it
#   (Lyrion's Settings → Player → Audio asks the same of the player: maxTransitionDuration, canDoReplayGain).
# Every change is logged, old → new, with who asked (Lyrion's log and the diagnostic log, tag "settings").
#   table(), itemFor($def, $get, $string, $player), check($def, $value, $player)   pure (lms-plugin/test/lyrionprefs.t)

use strict;

my $log;
sub init { $log = shift }

sub _range { my ($lo, $hi, $step) = @_; my @v; for (my $x = $lo; $x <= $hi + 1e-9; $x += $step) { push @v, 0 + sprintf('%.1f', $x) } return @v }
sub _n { my $v = shift; return (defined $v && $v =~ /^-?[0-9]+(?:\.[0-9]+)?$/) ? 0 + $v : undef }

# [section, key, scope, kind, label token, note token, choices (value => token, or a code for numbers), when, after]
my @TABLE = (
	{ section => 'player', key => 'replayGainMode', scope => 'player', label => 'SETUP_REPLAYGAINMODE', note => 'SETUP_REPLAYGAINMODE_DESC',
		choices => [0 => 'REPLAYGAIN_DISABLED', 1 => 'REPLAYGAIN_TRACK_GAIN', 2 => 'REPLAYGAIN_ALBUM_GAIN', 3 => 'REPLAYGAIN_SMART_GAIN'], when => 'replayGain' },
	{ section => 'player', key => 'remoteReplayGain', scope => 'player', label => 'SETUP_REPLAYGAIN_REMOTE', note => 'SETUP_REPLAYGAIN_REMOTE_DESC',
		numbers => sub { _range(-20, 20, 1) }, unit => ' dB', when => 'replayGain' },
	{ section => 'player', key => 'transitionType', scope => 'player', label => 'SETUP_TRANSITIONTYPE', note => 'SETUP_TRANSITIONTYPE_DESC',
		choices => [0 => 'TRANSITION_NONE', 1 => 'TRANSITION_CROSSFADE', 2 => 'TRANSITION_FADE_IN', 3 => 'TRANSITION_FADE_OUT', 4 => 'TRANSITION_FADE_IN_OUT'], when => 'transition' },
	{ section => 'player', key => 'transitionDuration', scope => 'player', label => 'SETUP_TRANSITIONDURATION', note => 'SETUP_TRANSITIONDURATION_DESC',
		numbers => sub { _range(0, $_[0] && $_[0]{maxTransition} ? $_[0]{maxTransition} : 10, 1) }, unit => ' s', when => 'transition' },
	{ section => 'player', key => 'transitionSmart', scope => 'player', label => 'SETUP_TRANSITIONSMART', note => 'SETUP_TRANSITIONSMART_DESC',
		choices => [0 => 'SETUP_TRANSITIONSMART_OFF', 1 => 'SETUP_TRANSITIONSMART_ON'], when => 'transition' },
	{ section => 'player', key => 'playtrackalbum', scope => 'player', label => 'SETUP_PLAYTRACKALBUM', note => 'SETUP_PLAYTRACKALBUM_DESC',
		choices => [0 => 'SETUP_PLAYTRACKALBUM_0', 1 => 'SETUP_PLAYTRACKALBUM_1'] },
	{ section => 'player', key => 'defeatDestructiveTouchToPlay', scope => 'player', label => 'SETUP_DEFEAT_DESTRUCTIVE_TTP', note => 'SETUP_DEFEAT_DESTRUCTIVE_TTP_DESC',
		choices => [map { ($_ => "SETUP_DEFEAT_DESTRUCTIVE_TTP_$_") } 0 .. 4] },
	{ section => 'library', key => 'groupdiscs', scope => 'server', label => 'SETUP_GROUPDISCS', note => 'SETUP_GROUPDISCS_DESC',
		choices => [0 => 'SETUP_GROUPDISCS_0', 1 => 'SETUP_GROUPDISCS_1'], wipes => 1 },
	{ section => 'library', key => 'variousArtistAutoIdentification', scope => 'server', label => 'SETUP_VARIOUSARTISTS', note => 'SETUP_VARIOUSARTISTAUTOIDENTIFICATION_DESC',
		choices => [0 => 'SETUP_VARIOUSARTISTAUTOIDENTIFICATION_0', 1 => 'SETUP_VARIOUSARTISTAUTOIDENTIFICATION_1'], after => 'rescan' },
	{ section => 'library', key => 'autorescan', scope => 'server', label => 'SETUP_AUTO_RESCAN', note => 'SETUP_AUTO_RESCAN_DESC',
		choices => [1 => 'SETUP_AUTO_RESCAN_ENABLE', 0 => 'SETUP_AUTO_RESCAN_DISABLE'] },
	{ section => 'library', key => 'browseagelimit', scope => 'server', label => 'SETUP_BROWSEAGELIMIT', note => 'SETUP_BROWSEAGELIMIT_DESC',
		numbers => sub { (25, 50, 100, 200, 500, 1000, 5000) } },
	{ section => 'library', key => 'ignoredarticles', scope => 'server', label => 'SETUP_IGNOREDARTICLES', note => 'SETUP_IGNOREDARTICLES_DESC',
		kind => 'text', wipes => 1 },
);
my %BY = map { ($_->{key} => $_) } @TABLE;
my %SECTION = (player => 'PLAYER_SETTINGS', library => 'BEHAVIOR_SETTINGS');

sub table { @TABLE }
sub def { $BY{ $_[0] // '' } }

# The choices of [def] for a player whose abilities are [caps], with [value] among them (a value set elsewhere stays shown).
sub choicesOf {
	my ($d, $caps, $value, $string) = @_;
	return [] if ($d->{kind} // '') eq 'text';
	my @c;
	if ($d->{numbers}) { @c = map { { value => "$_", label => $_ . ($d->{unit} // '') } } $d->{numbers}->($caps) }
	else { my @p = @{ $d->{choices} }; while (my ($v, $t) = splice(@p, 0, 2)) { push @c, { value => "$v", label => $string->($t) } } }
	push @c, { value => "$value", label => $value . ($d->{unit} // '') } if defined $value && length $value && !grep { $_->{value} eq "$value" } @c;
	return \@c;
}

# When Lyrion acts on a change to [def] ([get] reads the server's prefs): rescan, wipe, or nothing.
sub _after { my ($d, $get) = @_; return $d->{wipes} ? ($get->('dontTriggerScanOnPrefChange') ? 'rescan' : 'wipe') : $d->{after} }

# The item as the apps draw it. [get]($key) reads the pref, [string]($token) Lyrion's words, [caps] the player's abilities.
sub itemFor {
	my ($d, $get, $string, $caps) = @_;
	my $v = $get->($d->{key});
	$v = '' unless defined $v;
	my $note = $string->($d->{note});
	$note =~ s/<[^>]+>/ /g; $note =~ s/\s+/ /g; $note =~ s/^ | $//g;
	return {
		key => $d->{key}, scope => $d->{scope}, kind => ($d->{kind} // 'choice'),
		label => $string->($d->{label}), note => $note, value => "$v",
		choices => choicesOf($d, $caps, $v, $string),
		(_after($d, $get) ? (after => _after($d, $get)) : ()),
	};
}

# Whether [value] may be written to [def] for [caps]: (1, the value to write) or (0, why).
sub check {
	my ($d, $value, $caps) = @_;
	return (0, 'no such setting') unless $d;
	return (0, 'no value') if !defined $value || ref $value;
	if (($d->{kind} // '') eq 'text') {
		my $t = "$value"; $t =~ s/^\s+|\s+$//g;
		return (0, 'too long') if length $t > 200;
		return (0, 'one line only') if $t =~ /[\r\n]/;
		return (1, $t);
	}
	my @ok = map { $_->{value} } @{ choicesOf($d, $caps, undef, sub { $_[0] }) };
	return (0, "not one of Lyrion's choices") unless grep { $_ eq "$value" } @ok;
	return (1, _n($value) // "$value");
}

# ---- Lyrion ---------------------------------------------------------------------------------------------------------------
sub _string { my $t = shift; my $s = eval { Slim::Utils::Strings::stringExists($t) ? Slim::Utils::Strings::string($t) : undef }; defined $s ? $s : $t }

sub _caps {
	my $c = shift or return {};
	my $max = eval { $c->maxTransitionDuration } || 0;
	return { transition => $max ? 1 : 0, maxTransition => $max, replayGain => (eval { $c->canDoReplayGain(0) } ? 1 : 0) };
}

sub _offered { my ($d, $caps) = @_; return !$d->{when} || $caps->{ $d->{when} } }

sub _getter {
	my ($d, $client) = @_;
	my $prefs = Slim::Utils::Prefs::preferences('server');
	return $d->{scope} eq 'player' ? sub { my $v = $client ? $prefs->client($client)->get($_[0]) : undef; defined $v ? $v : $prefs->get($_[0]) } : sub { $prefs->get($_[0]) };
}

sub answer {
	my $playerId = shift;
	my $client = (defined $playerId && length $playerId) ? Slim::Player::Client::getClient($playerId) : undef;
	my $caps = _caps($client);
	my %items;
	for my $d (@TABLE) {
		next if $d->{scope} eq 'player' && !$client;
		next unless _offered($d, $caps);
		push @{ $items{ $d->{section} } }, itemFor($d, _getter($d, $client), \&_string, $caps);
	}
	my @sections = map { { id => $_, title => ($_ eq 'player' && $client ? $client->name : _string($SECTION{$_})), items => $items{$_} } } grep { $items{$_} } qw(player library);
	return { player => ($client ? { id => $client->id, name => $client->name } : undef), sections => \@sections };
}

# (200, { item }) or (code, { error }).
sub change {
	my ($q, $who) = @_;
	my $d = def($q->{key});
	return (404, { error => 'No such Lyrion setting here' }) unless $d;
	my $client;
	if ($d->{scope} eq 'player') {
		$client = Slim::Player::Client::getClient($q->{player} // '');
		return (404, { error => 'That player is not connected to Lyrion' }) unless $client;
	}
	my $caps = _caps($client);
	return (400, { error => "That player doesn't have this setting" }) unless _offered($d, $caps);
	my ($ok, $v) = check($d, $q->{value}, $caps);
	return (400, { error => "Lyrion would not take that: $v" }) unless $ok;
	my $prefs = Slim::Utils::Prefs::preferences('server');
	my $get = _getter($d, $client);
	return (409, { error => 'Lyrion clears and rescans its library when this changes: asked without a yes', confirm => \1 })
		if (_after($d, $get) // '') eq 'wipe' && !$q->{confirm};
	my $was = $get->($d->{key});
	$d->{scope} eq 'player' ? $prefs->client($client)->set($d->{key}, $v) : $prefs->set($d->{key}, $v);
	my $item = itemFor($d, $get, \&_string, $caps);
	my $text = "Lyrion's $d->{key}" . ($client ? ' for "' . $client->name . '"' : '') . ': ' . ($was // '(unset)') . " \x{2192} $item->{value}" . ($who ? " (asked by $who)" : '');
	$log->info("mallard settings: $text") if $log;
	eval { Plugins::MallardHelper::ApiDiagnostics::line('info', 'settings', $text) if Plugins::MallardHelper::ApiDiagnostics::on() };
	return (200, { ok => \1, item => $item });
}

1;
