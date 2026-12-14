package Plugins::MallardHelper::FavSync;

# FAVOURITES BOTH WAYS (owner, 14 Dec, bug-list item 303: "favourites must work both ways … the main thing is to not cause
# race conditions"). Mallard's hearts (the store's "favourites") already went INTO Lyrion's own Favorites (ApiFavourites
# syncToLms); this brings Lyrion's back: an album favourited in Material, Lyrion's own pages or a Squeezebox's remote is
# a Mallard favourite, and one taken out of Lyrion's Favorites leaves Mallard's.
#   THE BASELINE: the favourites document keeps `lyrion` — every address in Lyrion's Favorites the last time the two were
#   put side by side (decoded) and the favourite key it stands for ('' for what isn't an album: a track, a station). It is
#   written IN THE SAME PUT as the entries, against the document's revision, so a heart tapped in Mallard meanwhile makes
#   this pass's write a conflict (tried again), never a lost change. What is new since the baseline was added in Lyrion;
#   what has gone was removed there. The first look (no baseline) only ADDS: nothing is taken out on a guess.
#   MALLARD'S OWN CHANGES write the baseline with their entries (ApiFavourites), so Lyrion's echo of them changes nothing.
#   WHEN: Lyrion's `favorites changed` (every save of its Favorites; 2 s later, several one), a library scan's end, and
#   30 s after the start. Never inside Lyrion's own work (Nested), never while a server mirrors the store (it keeps them).
#   WHICH ALBUM an address is: a library album's own (its favorites_url or extid), a `db:album.title=…&contributor.name=…`
#   by those names, a streaming album (qobuz:album:N, tidal://album:N, wimp:…) named by its service through `mallard
#   album` (ById.pm) — one at a time, asked again 10 minutes after a miss, and left out of the baseline until named.
#   reconcile($rows, $base, $list, $albumOf, $now)  the pure comparison: { rows, base, added, removed, pending, changed }
#   lyrionList()                                    Lyrion's Favorites, every folder: [{ url, title }], undef: can't say
#   forget($ix, $album, $key, $rowUrl, $base)       Mallard's removal of an album from Lyrion: every entry that is it

use strict;
use Encode ();
use MIME::Base64 ();
use Time::HiRes ();
use Plugins::MallardHelper::Ask;
use Plugins::MallardHelper::Browse;
use Plugins::MallardHelper::Favourites;
use Plugins::MallardHelper::Index;
use Plugins::MallardHelper::Nested;
use Plugins::MallardHelper::Search;
use Plugins::MallardHelper::Store;

use constant SOON => 2;      # Lyrion's Favorites saved: looked at this much later
use constant FIRST => 30;    # after the start
use constant BUSY => 60;     # a server mirrors the store: looked at again this much later
use constant RETRY => 600;   # a streaming album its service couldn't name: asked again this much later
use constant WAIT => 25;     # a service's answer waited for this long

my $log;
our %named;   # "service:id" => { title, artist, … } once named, [when it failed] after a miss

sub init {
	$log = shift;
	Slim::Control::Request::subscribe(sub { soon(SOON) }, [['favorites'], ['changed']]);
	Slim::Control::Request::subscribe(sub { soon(10) }, [['rescan'], ['done']]);
	Slim::Utils::Timers::setTimer(undef, Time::HiRes::time() + FIRST, \&_pass);
}

sub soon {
	Slim::Utils::Timers::killTimers(undef, \&_pass);
	Slim::Utils::Timers::setTimer(undef, Time::HiRes::time() + shift, \&_pass);
}

sub _dec { Plugins::MallardHelper::Favourites::decodeUrlLoose(@_) }

# Lyrion's Favorites, every folder, each that has an address.
sub lyrionList {
	my $all = eval { Slim::Plugin::Favorites::OpmlFavorites->new->all(qr/./) };
	return undef unless ref $all eq 'ARRAY';
	return [ grep { ref $_ eq 'HASH' && defined $_->{url} && "$_->{url}" ne '' } @$all ];
}

# A streaming album's address: (service, id), else ().
sub streamOf {
	my $u = '' . (shift // '');
	return () unless $u =~ m{^(qobuz|wimp|tidal):(?://)?album:([A-Za-z0-9]+)$};
	return ($1 eq 'wimp' ? 'tidal' : $1, $2);
}

# Lyrion's address for a library album with no extid (Slim::Schema::Album::url): (title, artist), else ().
sub dbOf {
	my $u = '' . (shift // '');
	return () unless $u =~ /^db:album\.title=([^&]*)&contributor\.name=([^&]*)$/;
	return (_dec($1), _dec($2));
}

sub _fromRecord {
	my $r = shift;
	return { title => $r->{title}, artist => $r->{subtitle} // '', source => $r->{source}, image_key => $r->{image_key}, extid => $r->{extid},
		qobuz_id => Plugins::MallardHelper::Search::qobuzIdFromExtid($r->{extid}) };
}

# The album [raw] (an address in Lyrion's Favorites) stands for, over the index [ix]: { title, artist, … }; '' when it
# isn't an album; undef while a streaming album waits to be named.
sub albumOf {
	my ($ix, $raw) = @_;
	my $by = Plugins::MallardHelper::Search::tableOf('favSyncUrl', $ix->{records} || [], sub {
		my %m;
		for my $r (@{ $_[0] }) { for my $u (grep { defined $_ && $_ ne '' } $r->{favUrl}, $r->{extid}) { $m{ _dec($u) } //= $r } }
		return \%m;
	});
	my ($svc, $id) = streamOf($raw);
	my $rec = $by->{ _dec($raw) };
	$rec ||= $by->{"$svc:album:$id"} || ($svc eq 'tidal' ? $by->{"wimp:album:$id"} : undef) if $svc;
	return _fromRecord($rec) if $rec;
	if (my ($t, $a) = dbOf($raw)) {
		return '' unless length $t;
		my $r = Plugins::MallardHelper::Browse::findRecordByName($ix, $t, $a);
		return $r ? _fromRecord($r) : { title => $t, artist => $a };
	}
	return '' unless $svc;
	my $n = $named{"$svc:$id"};
	return ref $n eq 'HASH' ? $n : undef;
}

# Lyrion's Favorites [list] put beside Mallard's [rows] and the last [base] (undef: never looked). [albumOf]->(raw):
# as albumOf. Added in Lyrion → a Mallard favourite (an existing one gains its lms_url); gone from Lyrion → taken out of
# Mallard's, unless another entry still stands for that album. Nothing removed on a first look.
sub reconcile {
	my ($rows, $base, $list, $albumOf, $now) = @_;
	my @rows = @$rows;
	my %seen;
	my ($added, $removed, $pending, $changed) = (0, 0, 0, 0);
	for my $e (@$list) {
		my $d = _dec($e->{url});
		next if exists $seen{$d};
		if ($base && exists $base->{$d}) { $seen{$d} = $base->{$d}; next }
		my $al = $albumOf->($e->{url});
		unless (defined $al) { $pending++; next }
		my $k = ref $al ? Plugins::MallardHelper::Favourites::keyFor(Plugins::MallardHelper::Favourites::_str($al->{title}), Plugins::MallardHelper::Favourites::_str($al->{artist})) : undef;
		$seen{$d} = $k // '';
		next unless defined $k;
		my ($at) = grep { $rows[$_]{key} eq $k } 0 .. $#rows;
		if (defined $at) {
			next if Plugins::MallardHelper::Favourites::_or($rows[$at]{lms_url});
			$rows[$at] = { %{ $rows[$at] }, lms_url => '' . $e->{url} };
		}
		else {
			my $r = Plugins::MallardHelper::Favourites::addRow(\@rows, { %$al, lms_url => '' . $e->{url} }, $now);
			@rows = @{ $r->{rows} };
			$added++;
		}
		$changed = 1;
	}
	if ($base) {
		my %still = map { ($_ => 1) } grep { $_ ne '' } values %seen;
		my %gone = map { ($base->{$_} => 1) } grep { !exists $seen{$_} && ($base->{$_} // '') ne '' } keys %$base;
		for my $k (grep { !$still{$_} } keys %gone) {
			my $n = 0 + @rows;
			@rows = grep { $_->{key} ne $k } @rows;
			if (@rows != $n) { $removed++; $changed = 1 }
		}
	}
	my $same = $base && keys %$base == keys %seen && !grep { !exists $base->{$_} || $base->{$_} ne $seen{$_} } keys %seen;
	$changed = 1 unless $same;
	return { rows => \@rows, base => \%seen, added => 0 + $added, removed => 0 + $removed, pending => 0 + $pending, changed => $changed };
}

# Mallard's heart taken off [album] (favourite [key], stored lms_url [rowUrl]): every entry in Lyrion's Favorites that is
# it — the address it is filed under, the one it was stored with, or one the baseline [base] has for that key — deleted
# by its own text (Lyrion's match is exact), and [base] left saying what Lyrion still has. { ok, url, reason, error }.
sub forget {
	my ($ix, $album, $key, $rowUrl, $base) = @_;
	my $url = Plugins::MallardHelper::Favourites::lmsUrlFor($ix, $album, sub { Plugins::MallardHelper::Browse::findRecordByName($ix, @_) });
	my $list = lyrionList();
	unless ($list) {   # Lyrion's list can't be read: its address alone, as before
		return { ok => \0, url => undef, reason => 'no-address', error => 'not in the library yet' } unless $url;
		my $r = eval { Slim::Control::Request::executeRequest(undef, ['favorites', 'delete', "url:$url"]) };
		return $r && !$r->isStatusError ? { ok => \1, url => $url, reason => 'ok', error => undef } : { ok => \0, url => $url, reason => 'failed', error => 'Lyrion refused the favourite' };
	}
	my %its = map { ($_ => 1) } grep { $_ ne '' } map { _dec($_) } grep { defined $_ } $url, $rowUrl;
	my %mine = map { ($_->{url} => 1) } grep { my $d = _dec($_->{url}); $its{$d} || ($base && defined $key && ($base->{$d} // '') eq $key) } @$list;
	return { ok => \0, url => undef, reason => 'no-address', error => 'not in the library yet' } unless $url || %mine;
	for my $raw (keys %mine) {
		for (1 .. 5) {   # one entry a delete: an address filed twice goes twice
			last unless grep { $_->{url} eq $raw } @{ lyrionList() || [] };
			eval { Slim::Control::Request::executeRequest(undef, ['favorites', 'delete', "url:$raw"]) };
		}
	}
	my %left = map { (_dec($_->{url}) => 1) } @{ lyrionList() || [] };
	if ($base) { for my $d (keys %$base) { delete $base->{$d} if !$left{$d} && ($its{$d} || (defined $key && $base->{$d} eq $key)) } }
	my @stuck = grep { $left{ _dec($_) } } keys %mine;
	return @stuck ? { ok => \0, url => $url // $stuck[0], reason => 'failed', error => 'Lyrion kept the favourite' } : { ok => \1, url => $url // (keys %mine)[0], reason => 'ok', error => undef };
}

sub _imageKey {
	my $s = shift // '';
	return undef unless $s =~ m{^https?://}i;
	(my $k = MIME::Base64::encode_base64(Encode::encode('UTF-8', $s), '')) =~ tr{+/}{-_};
	$k =~ s/=+$//;
	return "url-$k";
}

# One streaming album named by its service, then the pass again.
sub _name {
	my ($svc, $id) = @_;
	Plugins::MallardHelper::Ask::ask(undef, ['mallard', 'album', "service:$svc", "id:$id"], sub {
		my ($r, $err) = @_;
		if ($r && Plugins::MallardHelper::Favourites::_or($r->{title})) {
			$named{"$svc:$id"} = { title => $r->{title}, artist => $r->{artist} // '', source => $svc, image_key => _imageKey($r->{image}),
				($svc eq 'qobuz' ? (qobuz_id => $id) : ()) };
		}
		else {
			$named{"$svc:$id"} = [time()];
			$log && $log->info("Lyrion's favourite $svc album $id couldn't be named: " . ($err // 'no title'));
		}
		soon(0.2);
	}, WAIT);
}

sub _pass {
	return if Plugins::MallardHelper::Nested::later(\&_pass);
	return soon(BUSY) if Plugins::MallardHelper::Store::mirrored();
	Plugins::MallardHelper::Index::ready(sub {
		my $ix = shift;
		return if Plugins::MallardHelper::Store::mirrored();
		my $list = lyrionList() or return;
		my ($doc, $rev) = Plugins::MallardHelper::Store::doc('favourites');
		$doc = {} unless ref $doc eq 'HASH';
		my $base = ref $doc->{lyrion} eq 'HASH' ? $doc->{lyrion} : undef;
		for my $e (@$list) {   # a streaming album to name first: one, then this again
			next if $base && exists $base->{ _dec($e->{url}) };
			my ($svc, $id) = streamOf($e->{url});
			next unless $svc && !defined albumOf($ix, $e->{url});
			my $n = $named{"$svc:$id"};
			next if ref $n eq 'ARRAY' && time() - $n->[0] < RETRY;
			return _name($svc, $id);
		}
		my $rows = Plugins::MallardHelper::Favourites::rowsOf($doc);
		my $r = reconcile($rows, $base, $list, sub { albumOf($ix, shift) }, int(time() * 1000));
		return unless $r->{changed};
		unless (defined Plugins::MallardHelper::Store::put('favourites', { %$doc, entries => $r->{rows}, lyrion => $r->{base} }, $rev)) {
			return soon(SOON);   # a heart tapped meanwhile: compared again over it
		}
		$log && $log->info("Lyrion's Favorites: $r->{added} added, $r->{removed} removed in Mallard's" . ($r->{pending} ? ", $r->{pending} still to name" : ''));
	});
}

1;
