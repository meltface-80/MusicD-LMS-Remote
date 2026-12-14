#!/usr/bin/perl
# BOOKMARKS BOTH WAYS WITH LYRION'S LIBRARY VIEWS (bug-list item 305): BookmarkViews.pm's rules and its Lyrion side, and
# ApiBookmarks' renames and deletes reaching Lyrion, on stand-ins.
use strict;
use warnings;
use FindBin;
use Time::HiRes ();

my ($pass, $fail) = (0, 0);
sub ok { my ($label, $cond) = @_; if ($cond) { $pass++; print "  [PASS] $label\n" } else { $fail++; print "  [FAIL] $label\n" } }

BEGIN {
	unshift @INC, sub { my (undef, $f) = @_; return unless $f =~ m{^Plugins/MallardHelper/(.+)$}; open(my $fh, '<', "$FindBin::Bin/../MallardHelper/$1") or return; return $fh };
	$INC{'Plugins/MallardHelper/Store.pm'} = 1;   # stood in below
}
require Plugins::MallardHelper::BookmarkViews;
require Plugins::MallardHelper::ApiBookmarks;
my $B = 'Plugins::MallardHelper::BookmarkViews';
my $n = 0; my $newId = sub { 'new' . ++$n };
my $never = sub { 0 }; my $always = sub { 1 };
my $rec = sub { my ($rows, $views, $gone, $lost) = @_; $n = 0; $B->can('reconcile')->($rows, $views, $gone || $never, $lost || {}, $newId, 7) };
my $names = sub { join '|', map { $_->{name} . (defined $_->{lyrion} ? "=$_->{lyrion}" : '') } @{ $_[0]{rows} } };

# ---- the rules -----------------------------------------------------------------------------------------------------
my $own = { id => 'bm_a', name => 'Hi-res', view => { bits => ['24'] }, at => 1 };
my $r = $rec->([$own], { '0a1b2c3d' => 'Jazz', 'ffff0000' => 'Hi-res' });
ok('a view made in Lyrion comes in as a bookmark on Focus\'s Lyrion view, linked by its short id (' . $names->($r) . ')',
	$names->($r) eq 'Hi-res|Hi-res (Lyrion)=ffff0000|Jazz=0a1b2c3d' && $r->{added} == 2
	&& join(',', @{ $r->{rows}[2]{view}{lib} }) eq '0a1b2c3d' && $r->{rows}[2]{id} eq 'new2' && $r->{rows}[2]{at} == 7);
ok('a name Mallard has already: the view comes in beside it, never over it', $r->{rows}[0] == $own);
my $rows = $r->{rows};
$r = $rec->($rows, { '0a1b2c3d' => 'Jazz', 'ffff0000' => 'Hi-res' });
ok('looked at again: nothing moves (a name made free is kept, never churned)', !$r->{added} && !$r->{removed} && !$r->{renamed} && $names->($r) eq $names->({ rows => $rows }));
$r = $rec->($rows, { '0a1b2c3d' => 'Cool jazz', 'ffff0000' => 'Hi-res' });
ok('renamed in Lyrion: the bookmark takes the name, keeping its id and place', $r->{renamed} == 1 && $r->{rows}[2]{name} eq 'Cool jazz' && $r->{rows}[2]{id} eq 'new2'
	&& $rows->[2]{name} eq 'Jazz');
$r = $rec->($rows, { 'ffff0000' => 'Hi-res' });
ok('a linked view missing but not deleted (its definition still kept): the bookmark stays', !$r->{removed} && $names->($r) eq $names->({ rows => $rows }));
$r = $rec->($rows, { 'ffff0000' => 'Hi-res' }, sub { $_[0] eq '0a1b2c3d' });
ok('deleted in Lyrion: its bookmark goes, the others stay', $r->{removed} == 1 && $names->($r) eq 'Hi-res|Hi-res (Lyrion)=ffff0000');
$r = $rec->($rows, { '0a1b2c3d' => 'Jazz', 'ffff0000' => 'Hi-res' }, $never, { bm_a => 1 });
ok('a Mallard bookmark whose own view was deleted in Lyrion goes (and a name it freed is taken back)', $r->{removed} == 1 && $names->($r) eq 'Hi-res=ffff0000|Jazz=0a1b2c3d');
$r = $rec->($rows, { '0a1b2c3d' => 'Jazz', 'ffff0000' => 'Hi-res' }, $always, { new1 => 1 });
ok('a linked bookmark is never taken for a lost one of Mallard\'s (only by its view)', !$r->{removed});
my @full = map { { id => "f$_", name => "B$_", view => {}, at => 1 } } 1 .. 50;
$r = $rec->(\@full, { '0a1b2c3d' => 'Jazz' });
ok('fifty bookmarks: none comes in (the cap)', !$r->{added} && @{ $r->{rows} } == 50);
$r = $rec->([], {});
ok('no views, no bookmarks: nothing', !@{ $r->{rows} } && !$r->{added});

# ---- Lyrion's side, on stand-ins -------------------------------------------------------------------------------------
my (%libs, %prefs, @timers, $doc, $rev, $mirrored, $lost, @did, $putFails);
{ no warnings qw(once redefine);
	*Slim::Music::VirtualLibraries::getLibraries = sub { \%libs };
	*Slim::Music::VirtualLibraries::getLibrary = sub { $libs{ $_[1] // '' } };
	*Slim::Music::VirtualLibraries::getNameForId = sub { $libs{ $_[1] } ? $libs{ $_[1] }{name} : '' };
	*Slim::Music::VirtualLibraries::unregisterLibrary = sub { push @did, "unregister $_[1]"; delete $libs{ $_[1] }; delete $prefs{"vlid_$_[1]"} };
	*Slim::Utils::Prefs::preferences = sub { bless {}, 'PrefsStandIn' };
	*PrefsStandIn::get = sub { $prefs{ $_[1] } };
	*PrefsStandIn::set = sub { $prefs{ $_[1] } = $_[2] };
	*Slim::Control::Queries::wipeCaches = sub { push @did, 'wiped' };
	*Slim::Utils::Timers::setTimer = sub { push @timers, [ $_[1], $_[2] ] };
	*Slim::Utils::Timers::killTimers = sub { my $c = $_[1]; @timers = grep { $_->[1] != $c } @timers };
	*Plugins::MallardHelper::Store::mirrored = sub { $mirrored };
	*Plugins::MallardHelper::Store::doc = sub { ($doc, $rev) };
	*Plugins::MallardHelper::Store::put = sub { return undef if $putFails || $_[2] != $rev; ($doc, $rev) = ($_[1], $rev + 1); $rev };
	*Plugins::MallardHelper::LyrionViews::lost = sub { $lost || {} };
}
my $passFn = \&Plugins::MallardHelper::BookmarkViews::pass;
%libs = (
	'0a1b2c3d' => { id => 'advSrch_1', name => 'Jazz' },                       # made in Material's advanced search
	'11112222' => { id => 'losslessPreferred', name => 'Lossless' },           # a plugin's (Extended Browse Modes)
	'33334444' => { id => 'mallard-bookmark:bm_a', name => 'Bookmark: Hi-res' }, # Mallard's own, kept
);
%prefs = map { ("vlid_$_" => { id => $libs{$_}{id}, name => $libs{$_}{name}, sql => 'x' }) } '0a1b2c3d', '33334444';
($doc, $rev) = ([ $own ], 4);
$passFn->();
ok('a look: the user\'s view comes in; a plugin\'s and Mallard\'s own don\'t', join('|', map { $_->{name} . ($_->{lyrion} ? "=$_->{lyrion}" : '') } @$doc) eq 'Hi-res|Jazz=0a1b2c3d' && $rev == 5);
ok('and the next look is set, a minute on', @timers == 1 && $timers[0][0] - Time::HiRes::time() > 59);
$passFn->();
ok('nothing moved: nothing written', $rev == 5);
$libs{'0a1b2c3d'}{name} = 'Cool jazz';
$passFn->();
ok('renamed in Lyrion: written', $rev == 6 && $doc->[1]{name} eq 'Cool jazz');
$mirrored = 1; $libs{'0a1b2c3d'}{name} = 'Hot jazz'; $passFn->(); $mirrored = 0;
ok('never while a server keeps the bookmarks', $rev == 6);
$putFails = 1; @timers = (); $passFn->(); $putFails = 0;
ok('changed at that moment: looked at again in seconds', $rev == 6 && grep { $_->[0] - Time::HiRes::time() < 3 } @timers);
$passFn->();
ok('and then written', $rev == 7 && $doc->[1]{name} eq 'Hot jazz');
delete $libs{'0a1b2c3d'}; $passFn->();
ok('a view missing whose definition Lyrion still keeps: its bookmark stays', $rev == 7 && @$doc == 2);
delete $prefs{'vlid_0a1b2c3d'}; $passFn->();
ok('deleted in Lyrion (view and definition gone): its bookmark goes', $rev == 8 && join('|', map { $_->{name} } @$doc) eq 'Hi-res');
$lost = { bm_a => 1 }; $passFn->(); $lost = undef;
ok('Mallard\'s own bookmark, its view deleted in Lyrion: gone', $rev == 9 && !@$doc);
sub main::idleStreams { $_[0]->() }
@timers = (); main::idleStreams($passFn);
ok('inside Lyrion\'s own work: put off, nothing done', $rev == 9 && @timers == 1 && $timers[0][0] - Time::HiRes::time() <= 5.1);

# ---- Mallard's changes reaching Lyrion (ApiBookmarks) -----------------------------------------------------------------
$libs{'0a1b2c3d'} = { id => 'advSrch_1', name => 'Jazz' }; $prefs{'vlid_0a1b2c3d'} = { id => 'advSrch_1', name => 'Jazz', sql => 'x' };
($doc, $rev) = ([ { id => 'bm_j', name => 'Jazz', view => { lib => ['0a1b2c3d'] }, at => 1, lyrion => '0a1b2c3d' }, { %$own } ], 20);
my $answer; my $done = sub { $answer = [@_] };
Plugins::MallardHelper::ApiBookmarks::_put({ id => 'bm_j', name => 'Late jazz', view => { lib => ['0a1b2c3d'] } }, $done);
ok('renamed in Mallard: the view renamed in Lyrion, and in the definition it keeps',
	$answer->[0] == 200 && $libs{'0a1b2c3d'}{name} eq 'Late jazz' && $prefs{'vlid_0a1b2c3d'}{name} eq 'Late jazz' && $doc->[0]{lyrion} eq '0a1b2c3d');
$libs{'0a1b2c3d'}{name} = 'Untouched';
Plugins::MallardHelper::ApiBookmarks::_put({ id => 'bm_j', name => 'Late jazz', view => { lib => ['0a1b2c3d'], genre => ['Jazz'] } }, $done);
ok('its Focus changed, its name not: the view left alone, still linked', $libs{'0a1b2c3d'}{name} eq 'Untouched' && $doc->[0]{lyrion} eq '0a1b2c3d');
Plugins::MallardHelper::ApiBookmarks::_put({ id => 'bm_a', name => 'Hi-res only' }, $done);
ok('a bookmark of Mallard\'s own renamed: no Lyrion view of the user\'s touched', $libs{'0a1b2c3d'}{name} eq 'Untouched');
@did = ();
my $before = $rev; $putFails = 1;
Plugins::MallardHelper::ApiBookmarks::_delete({ id => 'bm_j' }, $done); $putFails = 0;
ok('a delete the store refused (changed at that moment): Lyrion\'s view untouched', $answer->[0] == 409 && $libs{'0a1b2c3d'} && !@did);
Plugins::MallardHelper::ApiBookmarks::_delete({ id => 'bm_j' }, $done);
ok('deleted in Mallard: the view deleted in Lyrion, as its own Delete does', $answer->[0] == 200 && !$libs{'0a1b2c3d'} && !$prefs{'vlid_0a1b2c3d'}
	&& join('; ', @did) eq 'unregister 0a1b2c3d; wiped');
@did = ();
Plugins::MallardHelper::ApiBookmarks::_delete({ id => 'bm_a' }, $done);
ok('one of Mallard\'s own deleted: no Lyrion view of the user\'s deleted', $answer->[0] == 200 && !grep { /unregister/ } @did);

print "\n$pass/" . ($pass + $fail) . " passed\n";
exit($fail ? 1 : 0);
