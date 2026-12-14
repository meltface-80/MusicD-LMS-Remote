package Plugins::MallardHelper::BookmarkViews;

# BOOKMARKS BOTH WAYS WITH LYRION'S LIBRARY VIEWS (owner, 14 Dec, bug-list item 305: "Bookmarks should work both ways").
# A library view the user MADE in Lyrion or Material (their advanced search's "save as library view": a view whose
# definition Lyrion keeps, prefs virtualLibraries vlid_<short id>) is a Mallard bookmark: its view is Focus's Lyrion
# view (`lib`, item 295) and the bookmark carries `lyrion`, the view's short id. Renamed in Lyrion, the bookmark takes the
# name; deleted there (Material's or Lyrion's Delete: the view AND its definition gone), the bookmark goes. Renamed or
# deleted in Mallard (ApiBookmarks), the view is renamed or deleted in Lyrion at once. The other half, Mallard's own
# bookmarks as views "Bookmark: <name>", is LyrionViews.pm's; one deleted in Lyrion takes its bookmark with it (lost()).
# Views made by plugins (Extended Browse Modes' lossless or audiobooks, the Online Library's) are not the user's and stay
# out. NO RACE: everything here runs on Lyrion's one thread, a pass reads and writes the bookmarks with the store's
# revision check (a change in between: the pass is run again), and Mallard's own changes reach Lyrion in the same request.
#   reconcile($rows, $views, $gone, $lost, $newId, $now)   pure: { rows, added, removed, renamed }

use strict;
use Time::HiRes ();
use Plugins::MallardHelper::Bookmarks;
use Plugins::MallardHelper::Store;
use Plugins::MallardHelper::Nested;

use constant LOOK => 60;   # seconds between looks at Lyrion's views

# The name a view comes in under: its own, unless another bookmark has it ([taken]: lower-cased names).
sub _free {
	my ($name, $taken) = @_;
	return $name unless $taken->{ lc $name };
	for my $n ('', 2 .. 99) { my $s = "$name (Lyrion" . (length $n ? " $n" : '') . ')'; return $s unless $taken->{ lc $s } }
	return undef;
}

# The bookmarks brought to Lyrion's views. [views] { short id => name }: the user's views now; [gone] short id → 1 when
# Lyrion deleted it; [lost] { bookmark id => 1 }: Mallard's own bookmarks whose view was deleted in Lyrion.
sub reconcile {
	my ($rows, $views, $gone, $lost, $newId, $now) = @_;
	my (@out, %linked);
	my ($added, $removed, $renamed) = (0, 0, 0);
	for my $r (@{ $rows || [] }) {
		my $l = $r->{lyrion};
		if (!defined $l) { if ($lost->{ $r->{id} }) { $removed++ } else { push @out, $r } next }
		if (!exists $views->{$l}) { if ($gone->($l)) { $removed++ } else { push @out, $r; $linked{$l} = 1 } next }
		$linked{$l} = 1;
		push @out, $r;
	}
	my %taken = map { (lc $_->{name} => 1) } @out;
	for my $r (@out) {   # renamed in Lyrion
		next unless defined $r->{lyrion} && exists $views->{ $r->{lyrion} };
		delete $taken{ lc $r->{name} };
		my $name = _free($views->{ $r->{lyrion} }, \%taken);
		if (defined $name && $name ne $r->{name}) { $r = { %$r, name => $name }; $renamed++ }
		$taken{ lc $r->{name} } = 1;
	}
	for my $l (sort { $views->{$a} cmp $views->{$b} || $a cmp $b } keys %$views) {   # made in Lyrion
		next if $linked{$l};
		last if @out >= Plugins::MallardHelper::Bookmarks::MAX;
		my $name = _free($views->{$l}, \%taken) // next;
		$taken{ lc $name } = 1;
		push @out, { id => $newId->(), name => $name, view => { lib => [$l] }, at => $now, lyrion => $l };
		$added++;
	}
	return { rows => \@out, added => $added, removed => $removed, renamed => $renamed };
}


# ---- Lyrion ------------------------------------------------------------------------------------------------------------
my $log;
sub _VL { 'Slim::Music::VirtualLibraries' }
sub _prefs { Slim::Utils::Prefs::preferences('virtualLibraries') }
sub _kept { my $d = eval { _prefs()->get('vlid_' . shift) }; ref $d eq 'HASH' ? $d : undef }   # a view's definition, as Lyrion keeps it

# { short id => name } of the views the user made (Lyrion keeps their definition; not Mallard's own).
sub views {
	my $all = eval { _VL()->getLibraries() };
	return {} unless ref $all eq 'HASH';
	my %out;
	for my $real (keys %$all) {
		my $l = $all->{$real};
		next unless ref $l eq 'HASH' && !(($l->{id} // '') =~ /^mallard-/) && _kept($real);
		$out{"$real"} = '' . (eval { _VL()->getNameForId($real) } || $l->{name} || $real);
	}
	return \%out;
}

# Deleted in Lyrion: neither there nor kept (a view Lyrion just hasn't registered yet still has its definition).
sub _gone { my $real = shift; !(eval { _VL()->getLibrary($real) }) && !_kept($real) }

sub _told { eval { Slim::Control::Queries->wipeCaches }; Plugins::MallardHelper::LyrionLibraries::forget() if Plugins::MallardHelper::LyrionLibraries->can('forget') }

# A bookmark renamed in Mallard: its view too, where Lyrion keeps it and in its definition. 1 when done.
sub renameView {
	my ($real, $name) = @_;
	my $lib = eval { _VL()->getLibrary($real) } or return 0;
	$lib->{name} = $name;
	if (my $d = _kept($real)) { eval { _prefs()->set("vlid_$real", { %$d, name => $name }) } }
	_told();
	return 1;
}

# A bookmark deleted in Mallard: its view deleted in Lyrion, as its own Delete does (definition and players' choice too).
sub removeView {
	my $real = shift;
	eval { _VL()->unregisterLibrary($real) };
	$log->warn("mallard bookmark views: $@") if $@ && $log;
	_told();
	return 1;
}

sub _b36 { my $n = shift; my $s = ''; do { $s = (0 .. 9, 'a' .. 'z')[ $n % 36 ] . $s; $n = int($n / 36) } while $n; $s }
sub _id { 'bm_' . _b36(int(time() * 1000)) . join('', map { (0 .. 9, 'a' .. 'z')[ int(rand(36)) ] } 1 .. 6) }   # as ApiBookmarks'

# One look: Lyrion's views into the bookmarks, written only when something moved.
sub pass {
	Slim::Utils::Timers::killTimers(undef, \&pass);
	return if Plugins::MallardHelper::Nested::later(\&pass, 5);
	Slim::Utils::Timers::setTimer(undef, Time::HiRes::time() + LOOK, \&pass);
	return if Plugins::MallardHelper::Store::mirrored();   # the server keeps the bookmarks then
	my ($doc, $rev) = Plugins::MallardHelper::Store::doc('bookmarks');
	my $now = int(time() * 1000);
	my $rows = Plugins::MallardHelper::Bookmarks::rowsOf($doc, \&_id, $now);
	my $lost = Plugins::MallardHelper::LyrionViews->can('lost') ? Plugins::MallardHelper::LyrionViews::lost() : {};
	my $r = reconcile($rows, views(), \&_gone, $lost, \&_id, $now);
	return unless $r->{added} || $r->{removed} || $r->{renamed};
	if (defined Plugins::MallardHelper::Store::put('bookmarks', $r->{rows}, $rev)) {
		$log->info("mallard bookmark views: $r->{added} from Lyrion, $r->{renamed} renamed, $r->{removed} deleted there") if $log;
	}
	else { Slim::Utils::Timers::setTimer(undef, Time::HiRes::time() + 2, \&pass) }   # changed at that moment: again
}

sub init {
	$log = shift;
	Slim::Utils::Timers::setTimer(undef, Time::HiRes::time() + 40, \&pass);
}

1;
