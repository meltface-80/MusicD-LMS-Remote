#!/usr/bin/perl
# Plays from Lyrion's own history (item 291; LyrionHistory.pm rows): one row per album Lyrion counted plays of, standing for
# the plays past the log's own for that title (Mallard's own plays are in both), dated Lyrion's last play; none when the log
# already says it all. Views.pm playStats counts such a row n times; SmartListen takes n of 4 or more as one album play.
use strict;
use warnings;
use FindBin;
BEGIN { unshift @INC, sub { my (undef, $f) = @_; return unless $f =~ m{^Plugins/MallardHelper/(.+)$}; open(my $fh, '<', "$FindBin::Bin/../MallardHelper/$1") or return; return $fh } }
use Plugins::MallardHelper::Views;
use Plugins::MallardHelper::LyrionHistory;

my ($pass, $fail) = (0, 0);
sub ok { my ($label, $cond) = @_; if ($cond) { $pass++; print "  [PASS] $label\n" } else { $fail++; print "  [FAIL] $label\n" } }
my $rows = \&Plugins::MallardHelper::LyrionHistory::rows;
my $DAY = 86400;
my $T = 1_765_000_000;   # Lyrion's seconds

my @records = (
	{ id => 10, title => 'Kid A', subtitle => 'Radiohead' },
	{ id => 11, title => 'Blue', subtitle => 'Joni Mitchell' },
	{ id => 12, title => 'Set', subtitle => 'Band', partIds => [ 12, 13 ] },
	{ id => 14, title => 'Never', subtitle => 'Nobody' },
	{ id => 15, title => 'Mine', subtitle => 'Me' },
);
my $stats = { 10 => [ 7, $T - $DAY ], 11 => [ 2, $T - 400 * $DAY ], 12 => [ 3, $T - 9 * $DAY ], 13 => [ 4, $T - 2 * $DAY ], 15 => [ 2, $T - 5 * $DAY ] };
my $log = [ map { { ts => ($T - 5 * $DAY) * 1000, album => 'Mine', artist => 'Me', track => "t$_" } } 1, 2 ];
push @$log, { ts => ($T - 3 * $DAY) * 1000, album => 'kid a ', artist => 'Radiohead', track => 'x' };

my %by = map { ($_->{album} => $_) } @{ $rows->(\@records, $stats, $log) };
ok('Kid A: Lyrion counted 7, the log 1: a row of 6', $by{'Kid A'} && $by{'Kid A'}{n} == 6 && $by{'Kid A'}{lyrion} == 1);
ok('Kid A: dated Lyrion\'s last play, in ms', $by{'Kid A'}{ts} == ($T - $DAY) * 1000);
ok('Blue: played on other players, none in the log', $by{Blue} && $by{Blue}{n} == 2 && $by{Blue}{artist} eq 'Joni Mitchell');
ok('a merged set adds its parts, dated by the newest', $by{Set} && $by{Set}{n} == 7 && $by{Set}{ts} == ($T - 2 * $DAY) * 1000);
ok('never played in Lyrion: no row', !$by{Never});
ok('the log already holds every play, as late: no row', !$by{Mine});

my $stat = Plugins::MallardHelper::Views::playStats([ @$log, values %by ]);
ok('playStats: the log and Lyrion\'s row make Lyrion\'s count', $stat->{'kid a'}{count} == 7);
ok('playStats: the newest of both', $stat->{'kid a'}{lastTs} == ($T - $DAY) * 1000);
ok('playStats: an album only Lyrion saw', $stat->{blue}{count} == 2);

my %later = map { ($_->{album} => $_) } @{ $rows->(\@records, { 15 => [ 2, $T - $DAY ] }, $log) };
ok('the log has them all but Lyrion played it since: a row of none, at the later date', $later{Mine} && $later{Mine}{n} == 0 && $later{Mine}{ts} == ($T - $DAY) * 1000);
ok('the log saw more than Lyrion (a service): never below none', ($rows->(\@records, { 15 => [ 1, $T - $DAY ] }, $log)->[0] || {})->{n} == 0);
ok('nothing from Lyrion: no rows', !@{ $rows->(\@records, {}, $log) });

print "\n$pass passed, $fail failed\n";
exit($fail ? 1 : 0);
