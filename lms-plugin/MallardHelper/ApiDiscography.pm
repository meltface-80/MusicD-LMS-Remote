package Plugins::MallardHelper::ApiDiscography;

# AN ARTIST'S ALBUMS ON THE SERVICES AND AN ALBUM'S VERSIONS, SERVED BY LYRION (bug-list item 70, Step 3): a port of
# lib/discography.js's makeDiscography and routes —
#   GET /mallard/api/artist-discography?artist=&zone=   { artist, heading, albums, marked } — the albums the library hasn't
#   POST /mallard/api/artist-discography/owned { artist, title, on }   "I have this album" (item 294; store doc album-owned)
#   GET /mallard/api/album/versions?offset=&zone=        { versions, complete } (+ looked with debug=1)
#   GET /mallard/api/album/versions?url=|service=&title=&artist=&year=&zone=   a Qobuz or TIDAL album page's (item 137)
# through the MPP's engine and each app's own search (AppSearch.pm), no per-service code: the services in their order
# (Qobuz when it is usable, then TIDAL, Deezer, Spotify as Lyrion lists them). An artist: its search's artist row (by
# name, on the answer or in one of its first three folders), that artist's page (its albums, or its first four folders
# judged by their rows), else the search's albums credited to them. Versions: "artist title" searched on every service
# at once, fifteen seconds each. Each kept fifteen minutes per artist and player; a service that fails isn't kept.
# The choosing is Discography.pm (held to the server's by the parity test).
# WHAT THE LIBRARY HAS (item 294, a user: More on Qobuz repeated their albums): every album Lyrion files under the artist
# (its contributors, as the artist page: ApiBrowse lyrionAlbums), and every album crediting them or one of their parts; an
# album the owner marked "I have this" (album-owned, keyed by the page's artist and the title's key) is sent apart, as
# `marked`, so it can be unmarked. A single or an EP (Discography isShort: its title, or the artist's folder it came from)
# carries `short`; the apps leave them out until asked.

use strict;
use Time::HiRes ();
use Plugins::MallardHelper::Albums;
use Plugins::MallardHelper::ApiStreamingAlbum;
use Plugins::MallardHelper::ApiStreamingLib;
use Plugins::MallardHelper::AppSearch;
use Plugins::MallardHelper::Discography;
use Plugins::MallardHelper::Index;
use Plugins::MallardHelper::JS;
use Plugins::MallardHelper::Layers;
use Plugins::MallardHelper::Search;
use Plugins::MallardHelper::StreamingLib;
use Plugins::MallardHelper::Views;

use constant KEEP => 15 * 60;
use constant ASK => 15;
my %kept;   # key → { at, value }
my $n = 0;

sub routes { ('artist-discography' => \&_artist, 'album/versions' => \&_versions) }
sub posts { ('artist-discography/owned' => \&_own) }

sub _q { my $v = shift; ref $v eq 'ARRAY' ? $v->[0] : $v }
sub _ak { Plugins::MallardHelper::Search::artistKey(shift) // '' }
sub _rows { my $v = shift; ($v && $v->{menu} && $v->{menu}{rows}) || [] }
sub _opens { my $r = shift; ref $r eq 'HASH' && Plugins::MallardHelper::AppSearch::opens($r) }

# The services [pid] can look on, in their order, to [cb].
sub services {
	my ($pid, $cb) = @_;
	Plugins::MallardHelper::ApiServices::services(0, sub {
		my ($q) = grep { $_->{tag} eq 'qobuz' } @{ shift() || [] };
		my @out = $q && Plugins::MallardHelper::JS::truthy($q->{usable}) ? ('qobuz') : ();
		return $cb->(\@out) unless length $pid;
		Plugins::MallardHelper::AppSearch::apps($pid, sub {
			my %has = map { ($_->{tag} => 1) } @{ shift() || [] };
			$cb->([ @out, grep { $_ ne 'qobuz' && $has{$_} } @Plugins::MallardHelper::Discography::ORDER ]);
		});
	});
}

# What a folder or a header is called and pictured (Qobuz's "Singles (3)" wears …release-single.png in every language).
sub _named { my $r = shift; join ' ', Plugins::MallardHelper::JS::str($r->{title} // ''), Plugins::MallardHelper::JS::str($r->{image_path} // '') }

# A list's albums, each marked `short` when the header above it says singles or EPs (Qobuz's artist page lists its releases
# under Albums, EPs and Singles headers: item 294).
sub _sections {
	my $rows = shift;
	my ($sec, @out) = ('');
	for my $r (@$rows) {
		if (Plugins::MallardHelper::AppSearch::isAlbum($r)) { push @out, Plugins::MallardHelper::Discography::isShort('', $sec) ? +{ %$r, short => 1 } : $r; next }
		$sec = _named($r) if ref $r eq 'HASH';
	}
	return \@out;
}

# Every album of [artist] on app [tag] (each marked with its service), to [cb]; undef when the app failed.
sub onService {
	my ($tag, $artist, $pid, $cb) = @_;
	my $want = _ak($artist);
	Plugins::MallardHelper::AppSearch::search($tag, $artist, $pid, sub {
		my $r = shift or return $cb->(undef);
		return $cb->([]) if Plugins::MallardHelper::JS::truthy($r->{none}) || !$r->{menu};
		my $top = $r->{menu}{rows} || [];
		my $isArtist = sub { my $x = shift; _opens($x) && _ak(Plugins::MallardHelper::JS::str($x->{title} // '')) eq $want };
		my $mark = sub { $cb->([ map {
			my $short = $_->{short} || Plugins::MallardHelper::Discography::isShort($_->{title}, '');
			+{ %$_, service => $tag, ($short ? (short => 1) : ()) } } @{ shift() } ]) };
		my $page = sub {   # the artist's page: its albums, or its folders of them
			my $row = shift;
			Plugins::MallardHelper::AppSearch::_browse($row->{go}, $pid, 200, sub {
				my $v = shift or return $cb->(undef);
				my $rows = _rows($v);
				return $mark->(_sections($rows)) if Plugins::MallardHelper::AppSearch::mostlyAlbums($rows);
				my @folders = grep { _opens($_) } @$rows; splice @folders, 4 if @folders > 4;
				my @albums;
				my $next; $next = sub {
					my $f = shift @folders or do { undef $next; return $mark->(\@albums) };
					Plugins::MallardHelper::AppSearch::_browse($f->{go}, $pid, 200, sub {
						my $m = shift or do { undef $next; return $cb->(undef) };
						my $got = _rows($m);
						my $short = Plugins::MallardHelper::Discography::isShort('', _named($f));   # its Singles & EPs folder
						push @albums, map { $short ? +{ %$_, short => 1 } : $_ } @{ _sections($got) } if Plugins::MallardHelper::AppSearch::mostlyAlbums($got);
						$next->();
					});
				};
				$next->();
			});
		};
		my ($row) = grep { $isArtist->($_) } @$top;
		return $page->($row) if $row;
		my @folders = grep { _opens($_) } @$top; splice @folders, 3 if @folders > 3;   # its Artists folder
		my $next; $next = sub {
			my $f = shift @folders or do {   # no artist row: the albums the search found credited to them
				undef $next;
				my $found = $r->{albums} ? $r->{albums}{rows} : [ grep { Plugins::MallardHelper::AppSearch::isAlbum($_) } @$top ];
				return $mark->([ grep { _ak(Plugins::MallardHelper::Discography::artistOf($_)) eq $want } @$found ]);
			};
			Plugins::MallardHelper::AppSearch::_browse($f->{go}, $pid, 50, sub {
				my $v = shift or do { undef $next; return $cb->(undef) };
				my ($a) = grep { $isArtist->($_) } @{ _rows($v) };
				return $next->() unless $a;
				undef $next; $page->($a);
			});
		};
		$next->();
	});
}

# Every service's albums of [artist] for [pid], the services in their order, to [cb] (kept fifteen minutes unless one failed).
sub all {
	my ($artist, $pid, $cb) = @_;
	my $k = _ak($artist) . "|$pid";
	return $cb->($kept{$k}{value}) if $kept{$k} && time() - $kept{$k}{at} < KEEP;
	services($pid, sub {
		my @tags = @{ shift() };
		my (@out, $failed);
		my $next; $next = sub {
			my $tag = shift @tags;
			unless (defined $tag) { undef $next; $kept{$k} = { at => time(), value => \@out } unless $failed; return $cb->(\@out) }
			onService($tag, $artist, $pid, sub { my $got = shift; if ($got) { push @out, @$got } else { $failed = 1 } $next->() });
		};
		$next->();
	});
}

# App [tag]'s editions of [artist]'s [base] (key [k]): its own search for "artist title", its albums folder read to 100.
sub editionsOn {
	my ($tag, $artist, $base, $k, $pid, $cb) = @_;
	Plugins::MallardHelper::AppSearch::search($tag, "$artist $base", $pid, sub {
		my $r = shift or return $cb->(undef);
		return $cb->([]) if Plugins::MallardHelper::JS::truthy($r->{none}) || !$r->{menu};
		my $done = sub { $cb->([ map { +{ %$_, service => $tag } } @{ Plugins::MallardHelper::Discography::editionRows(shift, $artist, $k) } ]) };
		return $done->($r->{menu}{rows} || []) unless $r->{albums};
		Plugins::MallardHelper::AppSearch::_browse($r->{albums}{go}, $pid, 100, sub { my $v = shift or return $cb->(undef); $done->(($v->{menu} && $v->{menu}{rows}) || $r->{albums}{rows} || []) });   # an empty page is an answer
	});
}

# Every service's editions of [artist]'s [title] for [pid], asked all at once, fifteen seconds each, to [cb].
sub editions {
	my ($artist, $title, $pid, $cb) = @_;
	my $k = Plugins::MallardHelper::Discography::keyOf($title);
	my $at = 'v|' . _ak($artist) . "|$k|$pid";
	return $cb->($kept{$at}{value}) if $kept{$at} && time() - $kept{$at}{at} < KEEP;
	my $base = Plugins::MallardHelper::Albums::baseOf($title)->{base};
	services($pid, sub {
		my @tags = @{ shift() };
		return $cb->([]) unless @tags;
		my (%got, $failed, $left);
		$left = @tags;
		for my $tag (@tags) {
			my ($answered, $key) = (0, 'mallard-versions-' . ++$n);
			my $once = sub {
				return if $answered++;
				Slim::Utils::Timers::killTimers($key, \&_late);
				my $v = shift; $failed = 1 unless $v; $got{$tag} = $v || [];
				return if --$left;
				my @all = map { @{ $got{$_} } } @tags;   # in the services' order
				$kept{$at} = { at => time(), value => \@all } unless $failed;
				$cb->(\@all);
			};
			Slim::Utils::Timers::setTimer($key, Time::HiRes::time() + ASK, \&_late, sub { $once->(undef) });
			editionsOn($tag, $artist, $base, $k, $pid, $once);
		}
	});
}
sub _late { my (undef, $fail) = @_; $fail->() }

sub forget { %kept = () }

# --- the routes ---


# The library's albums of [artist], by their keys: Lyrion's own of the artist, and every album crediting them (item 294).
sub owned {
	my ($ix, $artist) = @_;
	my %owned;
	for my $r (@{ $ix ? $ix->{records} : [] }) {
		$owned{ Plugins::MallardHelper::Discography::keyOf($r->{title}) } = 1 if Plugins::MallardHelper::Discography::credits($r->{subtitle} // '', $artist);
	}
	my ($ids) = $ix && @{ $ix->{records} } ? Plugins::MallardHelper::ApiBrowse::lyrionAlbums($ix, $artist) : ([]);
	for my $id (@$ids) { my $r = $ix->{byId}{"$id"} or next; $owned{ Plugins::MallardHelper::Discography::keyOf($r->{title}) } = 1 }
	delete $owned{''};
	return \%owned;
}

# The titles' keys the owner marked "I have this" on [artist]'s page (store doc album-owned).
sub marks {
	my $ak = _ak(shift);
	my ($d) = Plugins::MallardHelper::Store::view('album-owned');
	return {} unless length $ak && ref $d eq 'HASH';
	return { map { (substr($_, length($ak) + 1) => 1) } grep { index($_, "$ak|") == 0 } keys %$d };
}

# "I have this album" ([on] 1) or not (0), for [title] on [artist]'s page.
sub _own {
	my ($q, $done) = @_;
	my $artist = Plugins::MallardHelper::JS::trim(Plugins::MallardHelper::JS::str(_q($q->{artist}) // ''));
	my $title = Plugins::MallardHelper::JS::trim(Plugins::MallardHelper::JS::str(_q($q->{title}) // ''));
	my ($ak, $k) = (_ak($artist), Plugins::MallardHelper::Discography::keyOf($title));
	return $done->(400, { error => 'artist and title required' }) unless length $ak && length $k;
	return $done->(409, { error => 'The Mallard server keeps your library changes while it runs: make this one there', server => \1 })
		if Plugins::MallardHelper::Store::mirrored();
	my ($d, $rev) = Plugins::MallardHelper::Store::doc('album-owned');
	$d = {} unless ref $d eq 'HASH';
	my $on = Plugins::MallardHelper::JS::truthy($q->{on});
	if ($on) { $d->{"$ak|$k"} = { title => $title, artist => $artist, at => 0 + int(time()) } } else { delete $d->{"$ak|$k"} }
	defined Plugins::MallardHelper::Store::put('album-owned', $d, $rev) or return $done->(409, { error => 'Changed at the same moment: try again' });
	$done->(200, { ok => \1, owned => ($on ? \1 : \0) });
}

sub _artist {
	my ($q, $done) = @_;
	my $artist = Plugins::MallardHelper::JS::trim(Plugins::MallardHelper::JS::str(_q($q->{artist}) // ''));
	return $done->(400, { error => 'artist required' }) unless length $artist;
	my $pid = Plugins::MallardHelper::ApiApps::player(_q($q->{zone}));
	return $done->(200, { artist => $artist, heading => '', albums => [] }) unless length $pid;
	Plugins::MallardHelper::Index::ready(sub {
		my $ix = shift;
		my $owned = owned($ix, $artist);
		my $mine = marks($artist);
		all($artist, $pid, sub {
			my $all = Plugins::MallardHelper::Discography::missing(shift, $owned);
			my $key = sub { Plugins::MallardHelper::Discography::keyOf($_[0]{title}) };
			$done->(200, { artist => $artist, heading => Plugins::MallardHelper::Discography::heading($all),
				albums => [ grep { !$mine->{ $key->($_) } } @$all ], marked => [ map { +{ %$_, marked => 1 } } grep { $mine->{ $key->($_) } } @$all ] });
		});
	});
}

sub _versions {
	my ($q, $done) = @_;
	my $o = exists $q->{offset} ? Plugins::MallardHelper::JS::num(_q($q->{offset})) : undef;   # absent: Number(undefined), NaN
	Plugins::MallardHelper::Index::ready(sub {
		my $ix = shift;
		my $rec = $ix && defined $o && $o == $o ? $ix->{byOffset}{$o} : undef;
		# a Qobuz or TIDAL album's page names it instead (item 137): the library's copy of that record, else the record
		# itself; the version that page shows is the one Viewing
		my $page = !exists $q->{offset} && length(Plugins::MallardHelper::JS::str(_q($q->{title}) // '')) ? _page($q) : undef;
		if ($page) {
			$rec = Plugins::MallardHelper::ApiStreamingAlbum::libraryCopy($ix, $page->{title}, $page->{artist})
				|| { title => $page->{title}, subtitle => Plugins::MallardHelper::StreamingLib::rowArtist($page->{artist}), year => $page->{year} };
		}
		return $done->(404, { error => "That album isn't in the library any more" }) unless $rec;
		my $artist = Plugins::MallardHelper::JS::str($rec->{subtitle} // '');
		# the album's grouped copies (item 64), as the server's
		my $own = defined $rec->{offset} ? Plugins::MallardHelper::Layers::copies($ix, $rec) : [];
		my $pid = Plugins::MallardHelper::ApiApps::player(_q($q->{zone}));
		my $answer = sub {
			my $rows = shift;
			my $v = Plugins::MallardHelper::Discography::versionsOf($rec, $own, $rows, \&Plugins::MallardHelper::Views::albumOut, sub { $ix->{byOffset}{ $_[0] } });
			viewing($v->{versions}, $page) if $page;
			my $debug = _q($q->{debug});
			# each version's + / − as its service's library says now, not only once Lyrion imported it (item 140)
			Plugins::MallardHelper::ApiStreamingLib::mark($v->{versions}, sub {
				$done->(200, { versions => $v->{versions}, complete => \1,
					(Plugins::MallardHelper::JS::truthy($debug) ? (looked => { player => (length $pid ? $pid : undef), found => $v->{found}, left => $v->{left} }) : ()) });
			});
		};
		return $answer->([]) unless length $pid;
		editions($artist, $rec->{title}, $pid, $answer);
	});
}

# The album page's names: { service, id, title, artist, year }.
sub _page {
	my $q = shift;
	my $url = Plugins::MallardHelper::JS::str(_q($q->{url}) // '');
	my $service = $url =~ m{^(?:tidal|wimp)://}i ? 'tidal' : $url =~ m{^qobuz://}i || length(Plugins::MallardHelper::JS::str(_q($q->{token}) // '')) ? 'qobuz'
		: Plugins::MallardHelper::JS::str(_q($q->{service}) // '');   # a Qobuz screen's album is named by its token
	my $y = Plugins::MallardHelper::JS::num(_q($q->{year}));
	return { service => $service, id => Plugins::MallardHelper::Discography::albumIdOf($url), title => Plugins::MallardHelper::JS::str(_q($q->{title})),
		artist => Plugins::MallardHelper::JS::str(_q($q->{artist}) // ''), year => ($y ? 0 + $y : undef) };
}

# Mark in [versions] the one [page] shows as Viewing, and no other: the service's copy by its id, else by its whole title
# (and year); else the library's import of it from that service.
sub viewing {
	my ($versions, $page) = @_;
	my $t = Plugins::MallardHelper::Search::normalize(Plugins::MallardHelper::Albums::bareTitle($page->{title})) // '';
	my $same = sub {
		my ($src, $title, $year, $url) = @_;
		return 0 unless $src eq $page->{service};
		my $id = Plugins::MallardHelper::Discography::albumIdOf($url);
		return $id eq $page->{id} ? 1 : 0 if length $id && length $page->{id};
		my $y = Plugins::MallardHelper::JS::num($year);
		return ((Plugins::MallardHelper::Search::normalize(Plugins::MallardHelper::Albums::bareTitle($title)) // '') eq $t && (!$y || !$page->{year} || $y == $page->{year})) ? 1 : 0;
	};
	$_->{current} = \0 for @$versions;
	my ($hit) = grep { $_->{kind} eq 'service' && $same->(Plugins::MallardHelper::JS::str($_->{source}), $_->{row}{title}, $_->{row}{year}, $_->{row}{url}) } @$versions;
	($hit) = grep { $_->{kind} eq 'library' && $same->($_->{source}, $_->{album}{title}, $_->{album}{year}, ($_->{album}{qobuz_id} ? "qobuz:album:$_->{album}{qobuz_id}" : undef)) } @$versions unless $hit;
	$hit->{current} = \1 if $hit;
	# a copy no search found is still one of them: the page itself, Viewing (it opens nothing, being open)
	$hit ||= { kind => 'service', source => $page->{service}, current => \1, label => Plugins::MallardHelper::Discography::_label($page->{title}, $page->{year}),
		row => { title => $page->{title}, subtitle => $page->{artist}, year => $page->{year}, service => $page->{service}, kind => 'playable', album_page => \1 } } if length $page->{service};
	@$versions = (($hit ? $hit : ()), grep { !$hit || $_ != $hit } @$versions);   # the open one first, as the library's page
	return $versions;
}

1;
