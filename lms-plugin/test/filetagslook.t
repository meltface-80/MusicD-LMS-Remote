#!/usr/bin/perl
# File tags' look over the library (item 276f; FileTags.pm look): Lyrion's database asked a page of tracks at a time,
# never the whole table at once; the end (files gone dropped, the tags compared, what was kept written) in time slices;
# a page that can't be read keeps what was known rather than dropping every file it didn't reach.
use strict;
use warnings;
use FindBin;
use File::Temp qw(tempdir);

my ($pass, $fail) = (0, 0);
sub ok { my ($label, $cond) = @_; if ($cond) { $pass++; print "  [PASS] $label\n" } else { $fail++; print "  [FAIL] $label\n" } }
BEGIN { unshift @INC, sub { my (undef, $f) = @_; return unless $f =~ m{^Plugins/MallardHelper/(.+)$}; open(my $fh, '<', "$FindBin::Bin/../MallardHelper/$1") or return; return $fh } }

my $dir = tempdir(CLEANUP => 1);
my (@timers, @asked, $failAt, $reads);
my @tracks = map { [ $_, "file:///m/$_.flac", 1 + int($_ / 10), 100, 1000 ] } 1 .. 4500;
{ package Db;
	sub new { bless {}, shift }
	sub selectrow_array { 0 + @tracks }
	sub selectall_arrayref { my ($s, $sql, undef, $after) = @_; push @asked, $sql; return undef if defined $failAt && $after >= $failAt;
		my ($lim) = $sql =~ /LIMIT (\d+)/; die "no LIMIT: the whole table\n" unless $lim; my @r = grep { $_->[0] > $after } @tracks; [ @r[0 .. ($lim < @r ? $lim : @r) - 1] ] }
	sub errstr { 'locked' } }
{ package Pref; sub get { $dir } }
{ no warnings 'once';
	*Slim::Utils::Timers::setTimer = sub { push @timers, $_[2] };
	*Slim::Utils::Timers::killTimers = sub {};
	*Slim::Utils::Prefs::preferences = sub { bless {}, 'Pref' };
	*Slim::Control::Request::subscribe = sub {};
	*Slim::Schema::dbh = sub { Db->new };
	*Slim::Music::Import::stillScanning = sub { 0 };
	*Slim::Formats::readTags = sub { $reads++; my $u = $_[1]; $u =~ m{/(\d+)\.flac} && $1 % 100 == 0 ? { STYLE => 'Dub' } : {} };
	*Plugins::MallardHelper::Store::view = sub { ({ fileTags => 1 }) }; $INC{'Plugins/MallardHelper/Store.pm'} = 1;
	*Plugins::MallardHelper::Perf::job = sub {}; $INC{'Plugins/MallardHelper/Perf.pm'} = 1;
}
require Plugins::MallardHelper::FileTags;
my $F = 'Plugins::MallardHelper::FileTags';
my @logged;
package L { sub info { push @logged, $_[1] } sub warn { push @logged, $_[1] } }
package main;
$F->can('init')->(bless {}, 'L');
@timers = ();
my $again = \&Plugins::MallardHelper::FileTags::look;
sub run { my $n = 0; while (my $t = shift @timers) { last if $t == $again; $n++; die "runaway after $n timers\n" if $n > 5000; $t->() } @timers = (); $n }   # up to the next look, six hours on

$F->can('look')->();
my $steps = run();
my $st = $F->can('status')->();
ok('every page asked by id, never the whole table (' . @asked . ' pages)', @asked == 3 && !grep { !/id > \? ORDER BY id LIMIT 2000/ } @asked);
ok('every file read once', $reads == 4500 && $st->{files} == 4500 && $st->{read} == 4500);
ok('the album tags found', $st->{albums} == 45 && !$st->{busy});
my $file = "$dir/mallard-filetags.json";
my $kept = do { open(my $fh, '<', $file) or die; local $/; JSON::XS->new->decode(<$fh>) };
ok('what was kept written whole, as the cache reads it', ref $kept->{files} eq 'HASH' && keys(%{ $kept->{files} }) == 4500 && defined $kept->{sig} && !-e "$file.tmp");

# a file gone: dropped from what is kept
pop @tracks; @asked = (); $reads = 0;
$F->can('look')->(); run();
$kept = do { open(my $fh, '<', $file) or die; local $/; JSON::XS->new->decode(<$fh>) };
ok('nothing read again; the file gone dropped', $reads == 0 && keys(%{ $kept->{files} }) == 4499);

# a page that can't be read: what was known stays (no file "gone" because it wasn't reached)
$failAt = 2000; @asked = (); $reads = 0; @logged = ();
$F->can('look')->(); run();
$st = $F->can('status')->();
$kept = do { open(my $fh, '<', $file) or die; local $/; JSON::XS->new->decode(<$fh>) };
ok('a page that failed: said, and nothing dropped', (grep { /could not be read/ } @logged) && keys(%{ $kept->{files} }) == 4499 && $st->{albums} == 44);

print "\n$pass/" . ($pass + $fail) . " file tags look tests passed.\n";
exit($fail ? 1 : 0);
