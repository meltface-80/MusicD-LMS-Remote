package Plugins::MallardHelper::ApiSettings;

# THE APP'S SETTINGS, SERVED BY LYRION (bug-list item 70, Step 3), in the server's shapes:
#   GET /mallard/api/settings/home-rows    POST { rows } (answered with what was STORED, repaired, and the pages added: item 270)
#   GET /mallard/api/settings/features     every opt-in feature, and whether any album is merged (the side menu)
#   GET /mallard/api/settings/shelf        POST { enabled: true|false }
#   GET /mallard/api/settings/share-card   POST { review?, genres? } (whether the card carries the review, its genre line)
#   GET /mallard/api/settings/online-rescan POST { per_day: 0|1|3|6 } (Lyrion's online library imported N times a day, item 147)
#   GET /mallard/api/settings/file-tags    POST { on, album: [fields], track: [fields] } (tags read from the music files, item 157)
#   GET /mallard/api/settings/home-singles POST { show: true|false } (singles on Home and the random walls, item 286)
# Kept in the store's "settings"; every change refused while a server mirrors the store.

use strict;
use Plugins::MallardHelper::Settings;
use Plugins::MallardHelper::Store;
use Plugins::MallardHelper::OnlineRescan;
use Plugins::MallardHelper::FileTags;
use Plugins::MallardHelper::HomeSingles;

sub routes { ('settings/home-rows' => \&_rows, 'settings/features' => \&_features, 'settings/shelf' => \&_shelf, 'settings/share-card' => \&_card, 'settings/online-rescan' => \&_rescan, 'settings/file-tags' => \&_fileTags, 'settings/home-singles' => \&_singles) }
sub posts { ('settings/home-rows' => \&_setRows, 'settings/shelf' => \&_setShelf, 'settings/share-card' => \&_setCard, 'settings/online-rescan' => \&_setRescan, 'settings/file-tags' => \&_setFileTags, 'settings/home-singles' => \&_setSingles) }

sub _settings { my ($d, $rev) = Plugins::MallardHelper::Store::doc('settings'); (ref $d eq 'HASH' ? $d : {}, $rev) }

# [patch] laid over the stored settings: true, or the 409 answered (a server mirrors, or a newer copy met).
sub _save {
	my ($patch, $done) = @_;
	if (Plugins::MallardHelper::Store::mirrored()) { $done->(409, { error => 'The Mallard server keeps your settings while it runs: change them there', server => \1 }); return 0 }
	my ($s, $rev) = _settings();
	return 1 if defined Plugins::MallardHelper::Store::put('settings', { %$s, %$patch }, $rev);
	$done->(409, { error => 'Your settings changed at the same moment: try again' });
	return 0;
}

# The layout, and the plugins' pages added to it (item 270): each { id, tag, title } for the apps to name its row; and the
# rows whose plugin Lyrion doesn't have (item 274: ListenBrainz Fresh Releases removed, its two rows stayed listed), which the
# apps leave out of Settings → Home Screen. They stay in the layout, in their place and state, for the plugin's return.
sub _rows { my $s = (_settings())[0]; $_[1]->(200, rowsAnswer($s->{homeRows}, $s->{homeApps})) }
sub rowsAnswer {
	my ($rows, $apps) = @_;
	my $added = Plugins::MallardHelper::Settings::homeApps($apps);
	return { rows => Plugins::MallardHelper::Settings::repairHomeRows($rows, $added), apps => [ map { +{ id => $_->{id}, tag => $_->{tag}, title => $_->{title} } } @$added ],
		absent => Plugins::MallardHelper::Settings::absentRows(\&_has) };
}

# Whether Lyrion has the plugin answering command tag [tag] (its own `can <tag> items ?`): 1, 0, or undef when it can't say.
sub _has {
	my $tag = shift;
	my $r = eval { Slim::Control::Request::executeRequest(undef, ['can', $tag, 'items', '?']) };
	return undef unless $r && !$r->isStatusError;
	my $v = $r->getResult('_can');
	return defined $v ? ("$v" eq '1' ? 1 : 0) : undef;
}

sub _setRows {
	my ($q, $done) = @_;
	my $rows = $q->{rows};
	return $done->(400, { error => 'rows array required' }) unless ref $rows eq 'ARRAY';
	my $apps = Plugins::MallardHelper::Settings::homeApps((_settings())[0]{homeApps});
	my %known = map { $_ => 1 } @Plugins::MallardHelper::Settings::HOME_ROW_IDS, map { $_->{id} } @$apps;
	return $done->(400, { error => 'no recognisable rows' }) unless grep { ref $_ eq 'HASH' && defined $_->{id} && !ref $_->{id} && $known{ $_->{id} } } @$rows;
	# a page added to Home switched off is taken away for good, until added again by a long press (owner, item 270)
	my %off = map { ($_->{id} => 1) } grep { ref $_ eq 'HASH' && defined $_->{id} && !ref $_->{id} && "$_->{id}" =~ /^app:/ && Plugins::MallardHelper::Settings::_isFalse($_->{on}) } @$rows;
	my $kept = [ grep { !$off{ $_->{id} } } @$apps ];
	my $clean = Plugins::MallardHelper::Settings::repairHomeRows([ grep { !(ref $_ eq 'HASH' && defined $_->{id} && $off{ $_->{id} }) } @$rows ], $kept);
	_save({ homeRows => $clean, homeApps => $kept }, $done) or return;
	$done->(200, { ok => \1, %{ rowsAnswer($clean, $kept) } });
}

sub _merged {
	my ($d) = Plugins::MallardHelper::Store::doc('album-merges');
	my $rows = ref $d eq 'ARRAY' ? $d : ref $d eq 'HASH' && ref $d->{entries} eq 'ARRAY' ? $d->{entries} : [];
	my $ix = Plugins::MallardHelper::Index::current();
	return (0 + grep { ref $_ eq 'HASH' && $_->{id} && ref $_->{parts} eq 'ARRAY' && @{ $_->{parts} } >= 2 } @$rows) + (0 + @{ ($ix && $ix->{autoMerges}) || [] });
}

sub _features {
	my $f = Plugins::MallardHelper::Settings::features((_settings())[0]);
	$f->{smartPicks} = Plugins::MallardHelper::SmartBuild::enabled() ? \1 : \0 if Plugins::MallardHelper::SmartLink->can('on') && Plugins::MallardHelper::SmartLink::on();   # the Smart Picks plugin's switch (item 304)
	$_[1]->(200, { features => $f, merged => (_merged() ? \1 : \0) });
}

sub _shelf { $_[1]->(200, { enabled => Plugins::MallardHelper::Settings::features((_settings())[0])->{shelf} }) }

sub _setShelf {
	my ($q, $done) = @_;
	return $done->(400, { error => 'enabled must be true or false' }) unless Plugins::MallardHelper::Settings::isBool($q->{enabled});
	_save({ shelf => ($q->{enabled} ? \1 : \0) }, $done) or return;
	$done->(200, { ok => \1, enabled => ($q->{enabled} ? \1 : \0) });
}

sub _review { my $v = (_settings())[0]{shareCardReview}; Plugins::MallardHelper::Settings::_isFalse($v) ? \0 : \1 }   # !== false
# the genre line (item 199): off unless switched on (=== true)
sub _genres { my $v = (_settings())[0]{shareCardGenres}; Plugins::MallardHelper::Settings::_isTrue($v) ? \1 : \0 }
sub card { return { review => _review(), genres => _genres() } }
sub _card { $_[1]->(200, card()) }

# { review?, genres? }: either or both, each true or false (lib/sharecardprefs.js)
sub _setCard {
	my ($q, $done) = @_;
	my @keys = grep { exists $q->{$_} && defined $q->{$_} } qw(review genres);
	return $done->(400, { error => 'review or genres must be true or false' }) unless @keys;
	for my $k (@keys) { return $done->(400, { error => "$k must be true or false" }) unless Plugins::MallardHelper::Settings::isBool($q->{$k}) }
	my %patch;
	$patch{shareCardReview} = ($q->{review} ? \1 : \0) if grep { $_ eq 'review' } @keys;
	$patch{shareCardGenres} = ($q->{genres} ? \1 : \0) if grep { $_ eq 'genres' } @keys;
	_save(\%patch, $done) or return;
	$done->(200, { ok => \1, %{ card() } });
}

# How often Lyrion is asked to import the online library: { per_day, choices, usable (its Online Music Library on with
# Qobuz or TIDAL), last (seconds, the last time asked) }.
sub _rescan {
	my $last = Plugins::MallardHelper::OnlineRescan::_prefs()->get('onlineRescanAt');
	$_[1]->(200, { per_day => 0 + Plugins::MallardHelper::OnlineRescan::perDay((_settings())[0]), choices => [ map { 0 + $_ } @Plugins::MallardHelper::OnlineRescan::CHOICES ],
		usable => (Plugins::MallardHelper::OnlineRescan::usable() ? \1 : \0), last => (defined $last && $last =~ /^\d+$/ ? 0 + $last : undef) });
}

sub _setRescan {
	my ($q, $done) = @_;
	my $n = $q->{per_day};
	return $done->(400, { error => 'per_day must be one of ' . join(', ', @Plugins::MallardHelper::OnlineRescan::CHOICES) })
		unless defined $n && !ref $n && "$n" =~ /^\d+$/ && grep { $_ == $n } @Plugins::MallardHelper::OnlineRescan::CHOICES;
	_save({ onlineRescans => 0 + $n }, $done) or return;
	$done->(200, { ok => \1, per_day => 0 + $n });
}

# Tags read from the music files (item 157): { on, album, track (the field names read at each level), defaults, status
# (files, read, albums, tracks, busy, at: what the last look found) }.
sub _fileTagsOut {
	my $s = shift;
	my $st = Plugins::MallardHelper::FileTags::status();
	return { on => (Plugins::MallardHelper::FileTags::enabledIn($s) ? \1 : \0), album => Plugins::MallardHelper::FileTags::albumFields($s),
		track => Plugins::MallardHelper::FileTags::trackFields($s), defaults => { album => [@Plugins::MallardHelper::FileTags::ALBUM], track => [@Plugins::MallardHelper::FileTags::TRACK] },
		status => { files => 0 + ($st->{files} || 0), read => 0 + ($st->{read} || 0), albums => 0 + $st->{albums}, tracks => 0 + $st->{tracks},
			busy => ($st->{busy} ? \1 : \0), at => ($st->{at} ? 0 + $st->{at} : undef) } };
}
sub _fileTags { $_[1]->(200, _fileTagsOut((_settings())[0])) }

sub _setFileTags {
	my ($q, $done) = @_;
	my %patch;
	if (exists $q->{on}) {
		return $done->(400, { error => 'on must be true or false' }) unless Plugins::MallardHelper::Settings::isBool($q->{on});
		$patch{fileTags} = $q->{on} ? \1 : \0;
	}
	for ([ album => 'fileTagsAlbum' ], [ track => 'fileTagsTrack' ]) {
		next unless exists $q->{ $_->[0] };
		return $done->(400, { error => "$_->[0] must be a list of field names" }) unless ref $q->{ $_->[0] } eq 'ARRAY' || (defined $q->{ $_->[0] } && !ref $q->{ $_->[0] });
		$patch{ $_->[1] } = Plugins::MallardHelper::FileTags::names($q->{ $_->[0] });
	}
	return $done->(400, { error => 'on, album or track required' }) unless %patch;
	_save(\%patch, $done) or return;
	Plugins::MallardHelper::FileTags::restart();
	$done->(200, { ok => \1, %{ _fileTagsOut((_settings())[0]) } });
}

# Singles on Home (item 286, HomeSingles.pm): { show }, off unless switched on. A change draws today's random set again, so
# the Random albums row follows at once (a kept set from before would hold no singles until midnight).
sub _singlesOut { { show => (Plugins::MallardHelper::HomeSingles::shownIn(shift) ? \1 : \0) } }
sub _singles { $_[1]->(200, _singlesOut((_settings())[0])) }
sub _setSingles {
	my ($q, $done) = @_;
	return $done->(400, { error => 'show must be true or false' }) unless Plugins::MallardHelper::Settings::isBool($q->{show});
	_save({ homeSingles => (Plugins::MallardHelper::Settings::_isTrue($q->{show}) ? \1 : \0) }, $done) or return;
	eval { Plugins::MallardHelper::ApiBrowse::clear('random') };
	$done->(200, { ok => \1, %{ _singlesOut((_settings())[0]) } });
}

1;
