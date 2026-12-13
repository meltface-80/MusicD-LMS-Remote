package Plugins::MallardHelper::OnlineGenres;

# GENRES AND STYLES FROM THE WEB FOR EVERY ALBUM (owner, 12 Dec, bug-list item 287; a user's: "I have looked at the metadata
# issues around genres and styles in LMS and it really does not handle it well at all. Hoping you can overlay that into
# Mallard"). Lyrion knows only the genres in the files' tags. Music & Artist Information's Discogs lookup (MAI's own, with its
# own key and its 60-day cache) names a release's genres ("Rock") and its STYLES, the finer ones ("Shoegaze", "Post-Punk");
# MAI's own service names genres when Discogs has no such release. The plugin asks once per album in the background and keeps
# the answers in the store doc `album-genres`:
#   a   { key => { g => [genres], s => [styles], at => secs } }   key: a streaming album's extid, else "k:" + its favourites
#       key (title + artist as Lyrion first named them, so a rescan keeps it); [] = none found, asked again after RETRY
# At each index build (Index.pm, after StreamGenres) the records are stamped: a library album's genres are its tags' FIRST
# (its main genre stays the file's), then the web's; every album, streaming ones too, carries `styles` (the Library's Focus →
# Style). A streaming album's genres are StreamGenres.pm's. Nothing is ever written to a file or to Lyrion. The finding runs
# one ask at a time, albums with no genre of their own first, only while MAI is enabled, no server mirrors the store and
# Lyrion isn't scanning. lms-plugin/test/onlinegenres.t holds it.

use strict;
use Time::HiRes ();
use Plugins::MallardHelper::AlbumGenres;
use Plugins::MallardHelper::Favourites;
use Plugins::MallardHelper::Nested;
use Plugins::MallardHelper::Perf;
use Plugins::MallardHelper::StreamGenres;
# Store and the other plugins are named in full and loaded by Lyrion: the pure half loads outside it.

use constant RETRY => 30 * 86400;   # an album the web knew nothing of is asked again after this
use constant GAP => 1.5;            # seconds between two asks (Discogs allows 60 a minute)
use constant WAIT => 20;            # seconds an answer is waited for
use constant SAVE_EVERY => 25;
use constant MAX => 4;              # web genres kept for an album
use constant MAX_STYLES => 6;

my ($log, $busy, $gen) = (undef, 0, 0);

sub _list { my $v = shift; ref $v eq 'ARRAY' ? [ grep { length } map { defined $_ && !ref $_ ? '' . $_ : '' } @$v ] : [] }
sub _map { my ($d, $k) = @_; ref $d eq 'HASH' && ref $d->{$k} eq 'HASH' ? $d->{$k} : {} }
# Names, each once, none that is no genre ("No Genre", a service's name), at most [max].
sub clean {
	my ($v, $max) = @_;
	my @l = grep { !Plugins::MallardHelper::StreamGenres::placeholder($_) } @{ _list(ref $v eq 'ARRAY' ? $v : defined $v && !ref $v ? [$v] : []) };
	my $u = Plugins::MallardHelper::AlbumGenres::unionGenres([ \@l ]);
	splice @$u, $max if $max && @$u > $max;
	return $u;
}

# The key [rec]'s answer is kept under: a streaming album's extid, else "k:" + its favourites key. undef: no title.
sub keyOf {
	my $rec = shift;
	return undef unless ref $rec eq 'HASH';
	return '' . $rec->{extid} if Plugins::MallardHelper::StreamGenres::serviceOf($rec);
	my $k = Plugins::MallardHelper::Favourites::keyFor($rec->{origTitle} // $rec->{title}, $rec->{origArtist} // $rec->{subtitle});
	return defined $k ? "k:$k" : undef;
}

# [rec]'s genres from its tags, kept the first time it is stamped (a stamp adds to them).
sub _tags { my $rec = shift; $rec->{_tagGenres} ||= [ @{ Plugins::MallardHelper::AlbumGenres::genresOf($rec) } ] }

# Stamps [records] with what [doc] (the store doc) knows; how many changed.
sub stamp {
	my ($records, $doc) = @_;
	my $a = _map($doc, 'a');
	my $changed = 0;
	for my $rec (@{ $records || [] }) {
		my $key = keyOf($rec) // next;
		my $e = $a->{$key};
		next unless ref $e eq 'HASH';
		my $styles = clean($e->{s}, MAX_STYLES);
		my $was = join "\x1f", @{ _list($rec->{styles}) };
		if (@$styles) { $rec->{styles} = $styles } else { delete $rec->{styles} }
		$changed++ if join("\x1f", @$styles) ne $was;
		next if Plugins::MallardHelper::StreamGenres::serviceOf($rec);   # a streaming album's genres are StreamGenres'
		my $own = [ grep { !Plugins::MallardHelper::StreamGenres::placeholder($_) } @{ _tags($rec) } ];
		my $all = Plugins::MallardHelper::AlbumGenres::unionGenres([ $own, clean($e->{g}, MAX) ]);
		next if !@$all || join("\x1f", @$all) eq join("\x1f", @{ Plugins::MallardHelper::AlbumGenres::genresOf($rec) });
		$rec->{genres} = [ @$all ];
		$rec->{genre} = $all->[0];
		$changed++;
	}
	$gen++ if $changed;
	return 0 + $changed;
}

# A record's styles (the Focus → Style facet).
sub stylesOf { my $r = shift; ref $r eq 'HASH' ? _list($r->{styles}) : [] }

# Changes with every stamp that moved a genre or a style (Api.pm's kept views and the Shelf are keyed on it).
sub signature { 0 + $gen }

sub init { $log = shift }
sub _doc { my ($d) = Plugins::MallardHelper::Store::view('album-genres'); ref $d eq 'HASH' ? $d : {} }
sub stampFromStore { my $records = shift; stamp($records, _doc()) }
sub _can { !Plugins::MallardHelper::Store::mirrored() }
sub _lyrionScanning { eval { Slim::Music::Import->stillScanning() } ? 1 : 0 }
sub _later { my ($s, $cb) = @_; Slim::Utils::Timers::setTimer(undef, Time::HiRes::time() + $s, $cb) }
sub _ready {
	# its Plugin.pm loads Discogs.pm (through AlbumInfo); required here too, as its own Importer does
	return eval { Slim::Utils::PluginManager->isEnabled('Plugins::MusicArtistInfo::Plugin') && (require Plugins::MusicArtistInfo::Discogs)
		&& Plugins::MusicArtistInfo::Discogs->can('getAlbum') } ? 1 : 0;
}

# [new]'s keys laid over the kept answers.
sub _save {
	my $new = shift;
	return 0 unless ref $new eq 'HASH' && %$new;
	for (1 .. 3) {
		my ($d, $rev) = Plugins::MallardHelper::Store::doc('album-genres');
		return 1 if defined Plugins::MallardHelper::Store::put('album-genres', { a => { %{ _map($d, 'a') }, %$new } }, $rev);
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

# The web's answer for [rec]: Discogs' release (its genres and styles), else, for a library album, MAI's own genres.
# [cb]->({ g, s }).
sub ask {
	my ($rec, $cb) = @_;
	my $args = { artist => '' . ($rec->{origArtist} // $rec->{subtitle} // ''), album => '' . ($rec->{origTitle} // $rec->{title} // '') };
	$args->{mbid} = '' . $rec->{mbid} if $rec->{mbid};
	$args->{extid} = '' . $rec->{extid} if $rec->{extid};
	_once(sub { my $done = shift; Plugins::MusicArtistInfo::Discogs->getAlbum(undef, sub { $done->(@_) }, $args) }, sub {
		my $info = shift;
		my ($g, $s) = ref $info eq 'HASH' ? (clean($info->{genre}, MAX), clean($info->{style}, MAX_STYLES)) : ([], []);
		return $cb->({ g => $g, s => $s }) if @$g || @$s || Plugins::MallardHelper::StreamGenres::serviceOf($rec)
			|| !eval { require Plugins::MusicArtistInfo::API; Plugins::MusicArtistInfo::API->can('getAlbumGenres') };
		_once(sub { Plugins::MusicArtistInfo::API->getAlbumGenres($_[0], $args) }, sub {
			my $res = shift;
			$cb->({ g => clean(ref $res eq 'HASH' ? $res->{genres} : undef, 2), s => [] });
		});
	});
}

# The albums to ask: each key once, none answered (or found nothing within RETRY), those with no genre of their own first.
sub todo {
	my ($records, $doc, $now) = @_;
	my $a = _map($doc, 'a');
	my (%had, @bare, @rest);
	for my $rec (@{ $records || [] }) {
		my $key = keyOf($rec) // next;
		next if $had{$key}++;
		my $e = $a->{$key};
		next if ref $e eq 'HASH' && (@{ _list($e->{g}) } || @{ _list($e->{s}) } || ($now // time()) - ($e->{at} || 0) < RETRY);
		my $own = [ grep { !Plugins::MallardHelper::StreamGenres::placeholder($_) } @{ Plugins::MallardHelper::AlbumGenres::genresOf($rec) } ];
		push @{ @$own ? \@rest : \@bare }, $rec;
	}
	return [ @bare, @rest ];
}

# After a build ([records]: the index's): the albums not asked yet, asked one at a time.
sub start {
	my $records = shift;
	return if $busy || !_can() || ref $records ne 'ARRAY' || !_ready();
	my @todo = @{ todo($records, _doc()) };
	return unless @todo;
	$busy = 1;
	$log->info('mallard genres: ' . (0 + @todo) . ' albums to look up on Discogs through Music & Artist Information') if $log;
	my (%new, $n);
	my $t0 = Time::HiRes::time();
	my $end = sub { _save(\%new); stamp($records, _doc()); $busy = 0;
		Plugins::MallardHelper::Perf::job('Genres and styles from the web', Time::HiRes::time() - $t0, ($n || 0) . ' asked') };
	my $next; $next = sub {
		return if Plugins::MallardHelper::Nested::later($next);
		my $rec = shift @todo;
		if (!$rec || !_can() || _lyrionScanning() || !_ready()) { undef $next; return $end->() }
		$n++;
		ask($rec, sub {
			my $got = shift;
			# MAI answers a failure as it answers none: none is asked again after RETRY
			$new{ keyOf($rec) } = { g => $got->{g}, s => $got->{s}, at => 0 + int(time()) };
			if (keys %new >= SAVE_EVERY) { _save(\%new); %new = (); stamp($records, _doc()) }
			_later(GAP, sub { $next->() if $next });
		});
	};
	$next->();
}

1;
