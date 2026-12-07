#!/usr/bin/perl
# What changed, as it changes (item 276d; Events.pm): Lyrion's notifications become numbered events on one channel,
# gathered per player, a hello first on every connection, nothing kept for a client but its socket.
use strict;
use warnings;
use FindBin;

my ($pass, $fail) = (0, 0);
sub ok { my ($label, $cond) = @_; if ($cond) { $pass++; print "  [PASS] $label\n" } else { $fail++; print "  [FAIL] $label\n" } }
BEGIN { unshift @INC, sub { my (undef, $f) = @_; return unless $f =~ m{^Plugins/MallardHelper/(.+)$}; open(my $fh, '<', "$FindBin::Bin/../MallardHelper/$1") or return; return $fh } }

# stand-ins for Lyrion
my (@timers, @subs, $closer, %written);
{ package Slim::Utils::Timers; sub setTimer { my (undef, $at, $code, @a) = @_; push @timers, [$at, $code, @a] } sub killTimers { my (undef, $code) = @_; @timers = grep { $_->[1] != $code } @timers } }
{ package Slim::Control::Request; sub subscribe { push @subs, [@_] } }
{ package Slim::Web::HTTP; sub addCloseHandler { $closer = $_[0] } sub addHTTPResponse { my ($c, $r, $body, $head, $more) = @_; push @{ $written{"$c"} }, [$$body, $head, $more] } }
{ package Conn; sub new { bless { up => 1, ip => $_[1] }, $_[0] } sub connected { $_[0]{up} } sub peerhost { $_[0]{ip} } }
{ package Resp; sub new { bless { h => {} }, $_[0] } sub code { $_[0]{code} = $_[1] if @_ > 1; $_[0]{code} } sub content_type { $_[0]{type} = $_[1] } sub header { $_[0]{h}{$_[1]} = $_[2] } }
{ package Player; sub new { bless { id => $_[1], group => $_[2] }, $_[0] } sub id { $_[0]{id} } sub syncGroupActiveMembers { @{ $_[0]{group} || [] } } }
{ package Req; sub new { my ($c, $client, @w) = @_; bless { client => $client, w => \@w }, $c } sub client { $_[0]{client} } sub getRequest { $_[0]{w}[$_[1]] } }
require Time::HiRes;
require Plugins::MallardHelper::Events;
my $E = 'Plugins::MallardHelper::Events';
sub fire { my @due = @timers; @timers = (); $_->[1]->(@$_[2 .. $#$_]) for @due }
sub events { my $c = shift; [ map { $_->[0] =~ /^data: (.*)$/m ? JSON::XS->new->decode($1) : () } @{ $written{"$c"} || [] } ] }

# ---- pure
my $cl = $E->can('classify');
my ($s, @w) = $cl->('playlist', 'newsong');
ok('a playlist change: the player\'s state and queue', $s == 1 && "@w" eq 'state queue');
($s, @w) = $cl->('mixer', 'volume');   ok('the volume: the player\'s volume', $s == 1 && "@w" eq 'volume');
($s, @w) = $cl->('power', 1);          ok('power: its state and the players list', $s == 1 && "@w" eq 'state players');
($s, @w) = $cl->('client', 'new');     ok('a player arrives: the server\'s players list', $s == 0 && "@w" eq 'players');
($s, @w) = $cl->('rescan', 'done');    ok('a scan done: the library', $s == 0 && "@w" eq 'library');
ok('a scan in progress, a client\'s other news, anything else: nothing', !$cl->('rescan', 'progress') && !$cl->('client', 'subscribe') && !$cl->('prefset', 'x'));

# ---- the channel
$E->can('init')->(undef);
ok('subscribed once, to the commands it reads', @subs == 1 && (grep { $_ eq 'playlist' } @{ $subs[0][1][0] }) && (grep { $_ eq 'rescan' } @{ $subs[0][1][0] }));
ok('a close handler', ref $closer eq 'CODE');
my $heard = $subs[0][0];
my $bed = Player->new('aa:01');
$heard->(Req->new($bed, 'playlist', 'newsong'));
ok('nobody listening: nothing gathered, no timer', !@timers);

my $c1 = Conn->new('10.0.0.5'); my $r1 = Resp->new;
$E->can('stream')->($c1, $r1);
ok('an event stream, kept open, never cached or transformed', $r1->{code} == 200 && $r1->{type} eq 'text/event-stream' && $r1->{h}{'Cache-Control'} =~ /no-store/ && $r1->{h}{'Cache-Control'} =~ /no-transform/);
my $first = $written{"$c1"}[0];
ok('headers and a hello at once, held open', $first->[1] == 1 && $first->[2] == 1 && $first->[0] =~ /^retry: 2000/);
my $hello = events($c1)->[0];
ok('the hello names this Lyrion\'s boot and the count so far', $hello->{hello} && $hello->{boot} =~ /^[0-9a-f]{8}$/ && $hello->{seq} == 0);
ok('a ping timer', scalar(grep { $_->[0] - Time::HiRes::time() > 14 } @timers) == 1);
@timers = ();

$heard->(Req->new($bed, 'playlist', 'jump'));
$heard->(Req->new($bed, 'playlist', 'newsong'));
$heard->(Req->new($bed, 'mixer', 'volume'));
ok('three notifications, one timer', @timers == 1);
fire();
my $ev = events($c1);
ok('gathered into ONE event for the player', @$ev == 2 && $ev->[1]{player} eq 'aa:01' && "@{ $ev->[1]{what} }" eq 'queue state volume');
ok('numbered, one up from the hello', $ev->[1]{seq} == 1);
ok('what made it is the log\'s, not the client\'s', !exists $ev->[1]{from});
ok('the SSE id is boot-seq', $written{"$c1"}[-1][0] =~ /^id: $hello->{boot}-1\n/);

my $c2 = Conn->new('10.0.0.6');
$E->can('stream')->($c2, Resp->new);
@timers = ();
my $kit = Player->new('aa:02'); my $den = Player->new('aa:03');
$kit->{group} = [$kit, $den];
$heard->(Req->new($kit, 'pause'));
$heard->(Req->new(undef, 'rescan', 'done'));
fire();
$ev = events($c2);
my %by = map { (defined $_->{player} ? $_->{player} : 'server') => $_ } grep { !$_->{hello} } @$ev;
ok('a synced group: every member told', $by{'aa:02'} && $by{'aa:03'} && "@{ $by{'aa:03'}{what} }" eq 'state');
ok('the server\'s own news: no player', $by{server} && "@{ $by{server}{what} }" eq 'library');
my @seqs = sort { $a <=> $b } map { $_->{seq} } values %by;
ok('every event its own number, none skipped', "@seqs" eq '2 3 4');
ok('both channels told the same', @{ events($c1) } == 5);

# a timer firing inside Lyrion's own work is put off (item 224)
$heard->(Req->new($bed, 'stop'));
my $t = $timers[0][1];
@timers = ();
sub main::idleStreams { $_[0]->() }
main::idleStreams(sub { $t->() });
ok('flushed inside Lyrion\'s work: put off, nothing sent', @timers == 1 && @{ events($c1) } == 5);
fire();
ok('then sent', @{ events($c1) } == 6 && events($c1)->[-1]{seq} == 5);

# a closed channel is let go; a dead socket is never written
$closer->($c2);
$c1->{up} = 0;
$heard->(Req->new($bed, 'stop'));
fire();
ok('closed: nothing more written to it, the dead one skipped', @{ events($c2) } == 5 && @{ events($c1) } == 6);
ok('stats: one open', $E->can('stats')->()->{open} == 1);
$closer->($c1);
ok('none open', $E->can('stats')->()->{open} == 0);

# at most MAX_STREAMS
my @many = map { Conn->new("10.0.1.$_") } 1 .. $E->MAX_STREAMS;
$E->can('stream')->($_, Resp->new) for @many;
my $late = Conn->new('10.0.2.1'); my $lr = Resp->new;
$E->can('stream')->($late, $lr);
ok('one too many: 503, closed, not kept', $lr->{code} == 503 && $written{"$late"}[0][2] == 0 && $E->can('stats')->()->{open} == $E->MAX_STREAMS);

print "\n$pass/" . ($pass + $fail) . " events tests passed.\n";
exit($fail ? 1 : 0);
