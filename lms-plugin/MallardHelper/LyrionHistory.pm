package Plugins::MallardHelper::LyrionHistory;

# PLAYS FROM LYRION'S OWN HISTORY (bug-list item 291; a user, 14 Dec: "it is best to use LMS data wherever possible", plays on
# Squeezebox hardware and Jivelite must count). Lyrion counts every player's plays per track in tracks_persistent (playcount,
# lastplayed); Mallard's own log (Plays.pm, the `plays` document) sees only what plays while the plugin watches, title by
# title. Every reader of the log (Not played in 6 months, Recently played, the Played filter, the play sorts, Album of the
# Day's "played today", radio's unheard pick, Smart Picks' seeds) reads it through plays() here: the log, then for each
# album ONE row standing for what Lyrion counted and the log didn't — { lyrion 1, n = Lyrion's plays past the log's for that
# title (never negative: Mallard's own plays are in both), ts = Lyrion's last play }. Views.pm playStats counts it n times;
# SmartListen.pm takes one with n of 4 or more as one album play (Lyrion keeps no sittings). The log stays as it is.
# The phone's plays away from home are in both too (LyrionPlays.pm counts them into Lyrion): the larger count wins, once.
#   plays($ix)     the log with Lyrion's rows, kept while the log, the index and Lyrion's counts are the same
#   signature()    changes when Lyrion's counts do (the kept library views' key)
#   rows($records, $stats, $log)   the pure part: Lyrion's rows (lyrionhistory.t)

use strict;
use Time::HiRes ();
# Store.pm (Lyrion's) is loaded by Api.pm: not used here, so rows() loads on plain Perl (lyrionhistory.t)
use Plugins::MallardHelper::Views;

use constant FRESH => 60;   # Lyrion's counts read at most once a minute (one query, on Lyrion's one thread)

my $AUDIO = q{tracks.audio = 1 AND tracks.content_type NOT IN ('cpl', 'src', 'ssp', 'dir')};
my ($readAt, $stats, $sig) = (0, {}, '0');
my ($keptKey, $kept);

# Lyrion's played albums: { album id => [plays, last played (s)] }, and a signature of them.
sub _read {
	return ($stats, $sig) if $readAt && Time::HiRes::time() - $readAt < FRESH;
	$readAt = Time::HiRes::time();
	my $dbh = eval { Slim::Schema->dbh } or return ($stats, $sig);
	my $got = eval { $dbh->selectall_arrayref(qq{
		SELECT tracks.album, SUM(tracks_persistent.playcount), MAX(tracks_persistent.lastplayed)
		FROM tracks JOIN tracks_persistent ON tracks_persistent.urlmd5 = tracks.urlmd5
		WHERE tracks_persistent.playcount > 0 AND tracks.album IS NOT NULL AND $AUDIO GROUP BY tracks.album
	}) } or return ($stats, $sig);   # statistics off, or the database busy: what was read last
	my %s = map { ('' . $_->[0] => [ 0 + ($_->[1] || 0), 0 + ($_->[2] || 0) ]) } @$got;
	my ($n, $last) = (0, 0);
	for (values %s) { $n += $_->[0]; $last = $_->[1] if $_->[1] > $last }
	($stats, $sig) = (\%s, join(':', 0 + keys %s, $n, $last));
	return ($stats, $sig);
}

sub signature { (_read())[1] }

# Lyrion's rows for [records] from [stats] (album id => [plays, last s]) beside the [log]'s rows.
sub rows {
	my ($records, $stats, $log) = @_;
	my $logged = Plugins::MallardHelper::Views::playStats($log);
	my @out;
	for my $rec (@{ $records || [] }) {
		next unless ref $rec eq 'HASH' && defined $rec->{title} && length $rec->{title};
		my @ids = ref $rec->{partIds} eq 'ARRAY' && @{ $rec->{partIds} } ? @{ $rec->{partIds} } : ($rec->{id});
		my ($n, $last) = (0, 0);
		for my $id (grep { defined } @ids) {
			my $s = $stats->{"$id"} or next;
			$n += $s->[0]; $last = $s->[1] if $s->[1] > $last;
		}
		next unless $n > 0;
		my $t = lc $rec->{title}; $t =~ s/^\s+|\s+$//g;
		my $seen = $logged->{$t} || { count => 0, lastTs => 0 };
		my $more = $n - $seen->{count}; $more = 0 if $more < 0;
		my $ts = $last ? $last * 1000 : 1;
		next unless $more > 0 || $ts > ($seen->{lastTs} || 0);
		push @out, { ts => 0 + $ts, album => $rec->{title}, artist => $rec->{subtitle} // '', track => '', duration => 0, lyrion => 1, n => 0 + $more };
	}
	return \@out;
}

# The play log with Lyrion's rows, for index [ix].
sub plays {
	my $ix = shift;
	my ($log, $rev) = Plugins::MallardHelper::Store::view('plays');
	$log = [] unless ref $log eq 'ARRAY';
	return $log unless $ix && ref $ix->{records} eq 'ARRAY';
	my (undef, $s) = _read();
	my $key = join '|', $rev // 0, $ix->{builtAt} || 0, "$ix", $s;
	return $kept if defined $keptKey && $keptKey eq $key;
	$kept = [ @$log, @{ rows($ix->{records}, $stats, $log) } ];
	$keptKey = $key;
	return $kept;
}

1;
