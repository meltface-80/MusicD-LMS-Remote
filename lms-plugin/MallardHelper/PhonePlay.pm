package Plugins::MallardHelper::PhonePlay;

# A PAUSE OR PLAY THE PHONE NEVER HEARD (owner, 14 Dec, item 310; MusicD meets Material 1.1.14's fix, ported). Lyrion's
# commands reach the phone over its event channel (Phones.pm events, SSE). Wi-Fi off, Lyrion still holds the old channel
# open — nothing tells it the phone has gone, and its writes get no error for minutes — while the phone moves to Tailscale
# and opens a new one a few seconds later. A Play pressed in between (from another remote: Mallard's own Play plays on the
# phone first, item 108) went down the dead channel and the phone stayed paused. So the last pause or resume is kept and
# told again when a channel opens, unless the phone has said it acted on it (its report: pos/started with `playing`);
# two minutes at most; a stop or a new track (a fresh add) ends it; a volume, a limit, the next track queued leave it.
# Telling it again is safe: a second resume to a phone that plays changes nothing, nor a second pause.
# A phone heard from within the last minute is only DOWN FOR A MOMENT: Lyrion resumes it in place (ResumeInPlace.pm)
# rather than restarting the track, which away would mean waiting for its Opus to be made. Pure: Phones.pm keeps the state.
#   sent($owed, $ev, $now)   what is owed after telling the phone [ev] (undef = nothing)
#   heard($owed, $report)    what is still owed after the phone's report
#   again($owed, $now)       the event to tell again on a channel opening, or undef
#   brief($seen, $now)       1 when a phone last heard from at [seen] (seconds) is only down for a moment

use strict;

use constant KEEP_S  => 120;   # a pause or play is told again for two minutes at most
use constant BRIEF_S => 60;    # heard from within this long: down for a moment

sub _on { my $v = shift; ref $v eq 'SCALAR' ? ($$v ? 1 : 0) : ($v ? 1 : 0) }

sub sent {
	my ($owed, $ev, $now) = @_;
	my $cmd = ref $ev eq 'HASH' ? ($ev->{cmd} // '') : '';
	return { cmd => $cmd, at => $now } if $cmd eq 'pause' || $cmd eq 'resume';
	return undef if $cmd eq 'stop' || ($cmd eq 'add' && _on($ev->{fresh}));
	return $owed;
}

sub heard {
	my ($owed, $r) = @_;
	return $owed unless $owed && ref $r eq 'HASH' && ($r->{ev} // '') =~ /^(?:pos|started)$/;
	my $playing = $r->{ev} eq 'started' ? 1 : _on($r->{playing});
	return $playing == ($owed->{cmd} eq 'resume' ? 1 : 0) ? undef : $owed;
}

sub again {
	my ($owed, $now) = @_;
	return $owed && $now - $owed->{at} <= KEEP_S ? { cmd => $owed->{cmd} } : undef;
}

sub brief { my ($seen, $now) = @_; return $seen && $now - $seen <= BRIEF_S ? 1 : 0 }

1;
