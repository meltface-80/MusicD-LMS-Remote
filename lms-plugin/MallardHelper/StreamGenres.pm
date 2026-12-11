package Plugins::MallardHelper::StreamGenres;

# STREAMING ALBUMS' GENRES (owner, bug-list item 283). Lyrion's own streaming imports give poor genres: TIDAL's plugin files
# every track under the genre "TIDAL" (TIDAL gives apps none), Qobuz's under the last step of Qobuz's genre tree only
# ("Vocal Jazz", never "Jazz"). Music & Artist Information (MAI) can add real ones (its "Look up missing genres for albums
# from online music services"), but only in a full rescan, and Lyrion's next online-library import puts the service's one
# genre back (Slim::Schema _createGenre deletes a track's genres when they differ from the import's). So the plugin keeps
# them itself, in the store doc `stream-genres`:
#   seen   { extid => [genres] }   the real genres Lyrion last gave a streaming album, kept when Lyrion takes them away
#   mai    { extid => { g => [genres], at => secs } }   MAI's own lookup (its API, else its Discogs), asked here for an album
#          with none, whether or not MAI's option is on; [] = none found, asked again after RETRY
#   qobuz  { at => secs, parents => { lc name => [names, nearest first] } }   Qobuz's genre tree (its plugin's getGenres),
#          read again after TREE: a Qobuz album counts under every genre above its own
# At each index build (Index.pm) the records are stamped: a streaming album's genres are Lyrion's real ones, else those kept,
# else MAI's — never the service's name once it has another — and, for a Qobuz album, the genres above each in Qobuz's tree
# after them (its main genre stays its own). The finding runs in the background after a build, one ask at a time, only
# while no server mirrors the store and Lyrion isn't scanning. lms-plugin/test/streamgenres.t holds it.

use strict;
use Time::HiRes ();
use Plugins::MallardHelper::Nested;
use Plugins::MallardHelper::Perf;
use Plugins::MallardHelper::AlbumGenres;
# Store, Index, ById and the other plugins are named in full and loaded by Lyrion: the pure half loads outside it.

use constant RETRY => 7 * 86400;    # an album MAI found nothing for is asked again after this
use constant TREE => 30 * 86400;    # Qobuz's genre tree is read again after this
use constant GAP => 1;              # seconds between two of MAI's lookups
use constant STEP => 0.2;           # seconds between two of Qobuz's genre lists
use constant WAIT => 20;            # seconds an answer is waited for
use constant SAVE_EVERY => 25;
use constant MAX_TREE => 500;       # Qobuz genre lists read at most

# An album's service by its extid's first word; a genre named as a service (or "No Genre", or nothing) is no genre.
my %SERVICE = (tidal => 'tidal', wimp => 'tidal', qobuz => 'qobuz', spotify => 'spotify', deezer => 'deezer');
my ($log, $busy, $gen) = (undef, 0, 0);
my %learn;   # extid => Lyrion's real genres, where they differ from those kept (saved by start)

sub serviceOf {
	my $rec = shift;
	return undef unless ref $rec eq 'HASH' && defined $rec->{extid} && !ref $rec->{extid};
	return lc('' . $rec->{extid}) =~ /^([a-z]+):/ && $SERVICE{$1} ? $SERVICE{$1} : undef;
}

sub placeholder {
	my $n = lc(defined $_[0] && !ref $_[0] ? '' . $_[0] : '');
	$n =~ s/^\s+//; $n =~ s/\s+$//;
	return ($n eq '' || $n eq 'no genre' || $SERVICE{$n}) ? 1 : 0;
}

sub _list { my $v = shift; ref $v eq 'ARRAY' ? [ grep { length } map { defined $_ && !ref $_ ? '' . $_ : '' } @$v ] : [] }
sub _map { my ($d, $k) = @_; ref $d eq 'HASH' && ref $d->{$k} eq 'HASH' ? $d->{$k} : {} }

# [rec]'s genres as Lyrion gave them: kept on the record the first time it is stamped (a stamp changes them).
sub _lyrion { my $rec = shift; $rec->{_lyrionGenres} ||= [ @{ Plugins::MallardHelper::AlbumGenres::genresOf($rec) } ] }
# Lyrion's genres for [rec] that are genres.
sub _own { [ grep { !placeholder($_) } @{ _lyrion(shift) } ] }

# Stamps [records] with what [doc] (the store doc) knows; how many changed. Lyrion's real genres not yet kept are noted.
sub stamp {
	my ($records, $doc) = @_;
	my ($seen, $mai, $parents) = (_map($doc, 'seen'), _map($doc, 'mai'), _map(_map($doc, 'qobuz'), 'parents'));
	my $changed = 0;
	for my $rec (@{ $records || [] }) {
		my $service = serviceOf($rec) or next;
		my $key = '' . $rec->{extid};
		my $own = _own($rec);
		my $kept = _list($seen->{$key});
		$learn{$key} = [ @$own ] if @$own && join("\x1f", @$own) ne join("\x1f", @$kept);
		my $m = $mai->{$key};
		my $base = @$own ? $own : @$kept ? $kept : ref $m eq 'HASH' ? _list($m->{g}) : [];
		my $all = !@$base ? _lyrion($rec) : $service ne 'qobuz' ? $base
			: Plugins::MallardHelper::AlbumGenres::unionGenres([ $base, map { _list($parents->{ lc $_ }) } @$base ]);
		next if join("\x1f", @$all) eq join("\x1f", @{ Plugins::MallardHelper::AlbumGenres::genresOf($rec) });
		if (@$all) { $rec->{genres} = [ @$all ]; $rec->{genre} = $all->[0] }
		else { delete $rec->{genres}; $rec->{genre} = undef }
		$changed++;
	}
	$gen++ if $changed;
	return 0 + $changed;
}

# Changes with every stamp that moved a genre (Api.pm's kept views and the Shelf are keyed on it).
sub signature { 0 + $gen }

sub init { $log = shift }
sub _doc { my ($d) = Plugins::MallardHelper::Store::view('stream-genres'); ref $d eq 'HASH' ? $d : {} }
sub stampFromStore { my $records = shift; stamp($records, _doc()) }
sub _can { !Plugins::MallardHelper::Store::mirrored() }
sub _lyrionScanning { eval { Slim::Music::Import->stillScanning() } ? 1 : 0 }
sub _later { my ($s, $cb) = @_; Slim::Utils::Timers::setTimer(undef, Time::HiRes::time() + $s, $cb) }

# [part] of the doc: 'seen' and 'mai' take [new]'s keys over what is kept; 'qobuz' is replaced by [new].
sub _save {
	my ($part, $new) = @_;
	return 0 unless ref $new eq 'HASH' && %$new;
	for (1 .. 3) {
		my ($d, $rev) = Plugins::MallardHelper::Store::doc('stream-genres');
		my %doc = map { ($_ => { %{ _map($d, $_) } }) } qw(seen mai qobuz);
		$doc{$part} = $part eq 'qobuz' ? $new : { %{ $doc{$part} }, %$new };
		return 1 if defined Plugins::MallardHelper::Store::put('stream-genres', \%doc, $rev);
	}
	return 0;
}

# [ask]->($cb) run once, [done] called ONCE: with the answer, or with nothing when it fails or WAIT passes first.
sub _once {
	my ($ask, $done) = @_;
	my $answered = 0;
	my $cb = sub { return if $answered++; $done->(@_) };
	_later(WAIT, sub { $cb->() });
	eval { $ask->($cb); 1 } or $cb->();
}

# After a build ([records]: the index's): Lyrion's genres kept, Qobuz's tree read when old, then MAI asked.
sub start {
	my $records = shift;
	return if $busy || !_can() || ref $records ne 'ARRAY';
	if (%learn) { my %l = %learn; %learn = (); _save('seen', \%l) }
	$busy = 1;
	_tree($records, sub { _askMai($records, sub { $busy = 0 }) });
}

sub _qobuzApi {
	my $api = eval {
		return undef unless Slim::Utils::PluginManager->isEnabled('Plugins::Qobuz::Plugin') && Plugins::Qobuz::Plugin->can('getAPIHandler');
		Plugins::Qobuz::Plugin::getAPIHandler();
	};
	return $api && eval { $api->can('getGenres') } ? $api : undef;
}

# Qobuz's genre tree, read a list at a time when a Qobuz album is in the library and the kept one is old.
sub _tree {
	my ($records, $then) = @_;
	my $q = _map(_doc(), 'qobuz');
	return $then->() if ($q->{at} && time() - $q->{at} < TREE) || !grep { (serviceOf($_) // '') eq 'qobuz' } @$records;
	my $api = _qobuzApi() or return $then->();
	my (%parents, %had, $n, $failed);
	my @queue = ([ undef, [] ]);
	my $t0 = Time::HiRes::time();
	my $next; $next = sub {
		return if Plugins::MallardHelper::Nested::later($next);
		my $job = shift @queue;
		if (!$job || $n >= MAX_TREE || !_can() || _lyrionScanning()) {
			undef $next;
			# the whole tree, or nothing: a tree read part-way would count albums under too few genres for a month
			if (!$job && !$failed && $n) { _save('qobuz', { at => 0 + int(time()), parents => \%parents }); stamp($records, _doc()) }
			Plugins::MallardHelper::Perf::job("Qobuz's genre tree", Time::HiRes::time() - $t0, ($n || 0) . ' lists read');
			return $then->();
		}
		$n++;
		_once(sub { $api->getGenres($_[0], $job->[0]) }, sub {
			my $r = shift;
			my $items = ref $r eq 'HASH' && ref $r->{genres} eq 'HASH' && ref $r->{genres}{items} eq 'ARRAY' ? $r->{genres}{items} : undef;
			if (!$items) {
				# the top list failed: nothing is known; a lower one: kept unread, the tree not kept (asked again next build)
				$failed = 1;
				$log->info("mallard genres: Qobuz's genre list did not come") if $log;
				@queue = ();
			}
			for my $g (@{ $items || [] }) {
				next unless ref $g eq 'HASH' && defined $g->{id} && !ref $g->{name} && length($g->{name} // '') && !$had{ '' . $g->{id} }++;
				my $name = '' . $g->{name};
				$parents{ lc $name } = Plugins::MallardHelper::AlbumGenres::unionGenres([ $parents{ lc $name } || [], $job->[1] ]) if @{ $job->[1] };
				push @queue, [ '' . $g->{id}, [ $name, @{ $job->[1] } ] ];   # its ancestors, nearest first
			}
			_later(STEP, sub { $next->() if $next });
		});
	};
	$next->();
}

sub _maiReady {
	return eval { Slim::Utils::PluginManager->isEnabled('Plugins::MusicArtistInfo::Plugin') && Plugins::MusicArtistInfo::API->can('getAlbumGenres') } ? 1 : 0;
}

# MAI's genres for [rec], as its own importer looks them up: its API (the first two), else its Discogs; [cb]->([genres]).
sub _maiGenres {
	my ($rec, $cb) = @_;
	my $args = { artist => '' . ($rec->{origArtist} || $rec->{subtitle} || ''), album => '' . ($rec->{origTitle} || $rec->{title} || ''),
		extid => '' . $rec->{extid} };
	_once(sub { Plugins::MusicArtistInfo::API->getAlbumGenres($_[0], $args) }, sub {
		my $res = shift;
		my @g = grep { !placeholder($_) } @{ _list(ref $res eq 'HASH' ? $res->{genres} : undef) };
		splice @g, 2 if @g > 2;
		return $cb->(\@g) if @g || !eval { Plugins::MusicArtistInfo::Discogs->can('getAlbum') };
		_once(sub { my $done = shift; Plugins::MusicArtistInfo::Discogs->getAlbum(undef, sub { $done->(@_) }, $args) }, sub {
			my $info = shift;
			my $d = ref $info eq 'HASH' ? $info->{genre} : undef;
			$cb->([ grep { !placeholder($_) } @{ _list(ref $d eq 'ARRAY' ? $d : defined $d ? [$d] : []) } ]);
		});
	});
}

# The streaming albums with no genre of their own, kept or found, asked of MAI one at a time.
sub _askMai {
	my ($records, $then) = @_;
	return $then->() unless _maiReady();
	my $d = _doc();
	my ($seen, $mai) = (_map($d, 'seen'), _map($d, 'mai'));
	my (%had, @todo);
	for my $rec (@$records) {
		serviceOf($rec) or next;
		my $key = '' . $rec->{extid};
		next if $had{$key}++ || @{ _own($rec) } || @{ _list($seen->{$key}) };
		my $m = $mai->{$key};
		next if ref $m eq 'HASH' && (@{ _list($m->{g}) } || time() - ($m->{at} || 0) < RETRY);
		push @todo, $rec;
	}
	return $then->() unless @todo;
	$log->info('mallard genres: ' . (0 + @todo) . ' streaming albums to ask Music & Artist Information') if $log;
	my (%new, $n);
	my $t0 = Time::HiRes::time();
	my $end = sub { _save('mai', \%new); stamp($records, _doc());
		Plugins::MallardHelper::Perf::job('Genres from Music & Artist Information', Time::HiRes::time() - $t0, ($n || 0) . ' asked'); $then->() };
	my $next; $next = sub {
		return if Plugins::MallardHelper::Nested::later($next);
		my $rec = shift @todo;
		if (!$rec || !_can() || _lyrionScanning() || !_maiReady()) { undef $next; return $end->() }
		$n++;
		_maiGenres($rec, sub {
			# MAI answers a failure as it answers none (its API drops the error): none is asked again after RETRY
			$new{ '' . $rec->{extid} } = { g => shift, at => 0 + int(time()) };
			if (keys %new >= SAVE_EVERY) { _save('mai', \%new); %new = (); stamp($records, _doc()) }
			_later(GAP, sub { $next->() if $next });
		});
	};
	$next->();
}

1;
