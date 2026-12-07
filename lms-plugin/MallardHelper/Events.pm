package Plugins::MallardHelper::Events;

# WHAT CHANGED, AS IT CHANGES (bug-list item 276d; the owner: "Mallard exactly what Material is, a dedicated skin with a
# native approach to LMS core server … no race conditions"). One Server-Sent Events channel, GET /mallard/api/events, that
# says WHICH THING CHANGED — never the thing itself: each app asks for it again through its usual route (zone-state, the
# queue, the zones), so what a screen shows always comes from one place, the route's answer, and an event can never be
# newer or older than it. Lyrion's own notifications feed it (Slim::Control::Request::subscribe): a player's playlist,
# transport, volume, power and seek; players coming and going and syncing; a scan done; Lyrion's favourites.
#   - Every event carries a sequence number, one counter for the channel's life, and the first line of every connection is
#     a hello with this Lyrion's `boot`. A client re-reads EVERYTHING on a hello (it missed what happened while it was
#     away) and on a gap in the numbers; so nothing said while it wasn't listening is ever lost.
#   - Notifications are gathered for COALESCE_S and sent as one event per player: a slider dragged, an album loaded (a
#     dozen playlist notifications) is one re-read, not twelve.
#   - Nothing is kept per client but its socket: no queue to grow, nothing to replay. At most MAX_STREAMS are held open; one
#     more is answered 503, and the apps poll as before.
#   - A comment every PING_S keeps each open (Lyrion closes a connection 75 s after its last write).
# Every connection, its end, and every event (with the notifications that made it) goes to the diagnostic log while it is
# on, tag "events".
#   classify($cmd, $sub)            pure: [player-scoped (1/0), what…] for one Lyrion notification, or () when it says nothing
#   stream($httpClient, $response)  the channel (Api.pm `__raw`)
#   stats()                         { open, seq, boot } for Lyrion's log and the tests

use strict;
use Plugins::MallardHelper::Nested;
use Time::HiRes ();
use JSON::XS ();

use constant COALESCE_S  => 0.15;
use constant PING_S      => 15;
use constant MAX_STREAMS => 48;

my $log;
my %streams;   # httpClient → { c, r, since, sent, who }
my %pending;   # player id ('' for the server) → { what → 1 }, plus { from → { "cmd sub" → 1 } }
my $armed = 0;
my $pinging = 0;
my $seq = 0;
my $boot = sprintf '%08x', int(rand(0xffffffff));
my $JSON = JSON::XS->new->utf8->canonical;

# ---- pure ---------------------------------------------------------------------------------------------------------------
my %PLAYER = (
	playlist => [qw(state queue)], mixer => ['volume'], pause => ['state'], play => ['state'], stop => ['state'],
	mode => ['state'], time => ['state'], newmetadata => ['state'], power => [qw(state players)], sync => [qw(state players)],
);
my %CLIENT = map { $_ => 1 } qw(new disconnect reconnect forget);

sub classify {
	my ($cmd, $sub) = @_;
	$cmd //= ''; $sub //= '';
	return (1, @{ $PLAYER{$cmd} }) if $PLAYER{$cmd};
	return (0, 'players') if $cmd eq 'client' && $CLIENT{$sub};
	return (0, 'library') if ($cmd eq 'rescan' && $sub eq 'done') || ($cmd eq 'library' && $sub eq 'changed');
	return (0, 'favourites') if $cmd eq 'favorites' && $sub eq 'changed';
	return ();
}

# The event for [player] ('' = the server) out of what was gathered: { seq, player, what, from } (what and from sorted).
sub event {
	my ($n, $player, $g) = @_;
	return { seq => 0 + $n, player => (length $player ? "$player" : undef), what => [sort keys %{ $g->{what} }], from => [sort keys %{ $g->{from} }] };
}

# ---- Lyrion ---------------------------------------------------------------------------------------------------------------
sub init {
	$log = shift;
	Slim::Web::HTTP::addCloseHandler(\&_gone);   # global, as Phones.pm's: dispatched by connection
	Slim::Control::Request::subscribe(\&_heard, [[keys %PLAYER, qw(client rescan library favorites)]]);
}

sub stats { { open => 0 + keys %streams, seq => 0 + $seq, boot => $boot } }

sub _diag {
	my ($level, $text) = @_;
	eval { Plugins::MallardHelper::ApiDiagnostics::line($level, 'events', $text) if Plugins::MallardHelper::ApiDiagnostics::on() };
}

sub _heard {
	my $request = shift;
	return unless %streams;   # nobody listening: nothing gathered
	my ($cmd, $sub) = ($request->getRequest(0), $request->getRequest(1));
	my ($scoped, @what) = classify($cmd, $sub);
	return unless @what;
	my @ids = ('');
	if ($scoped) {
		my $client = $request->client or return;
		# a synced group plays as one: each member's screens change with it
		my @members = eval { $client->syncGroupActiveMembers } ;
		@ids = map { $_->id } (@members ? @members : $client);
	}
	my $from = join ' ', grep { defined && length } $cmd, (ref $sub ? () : $sub);
	for my $id (@ids) {
		my $g = $pending{$id} ||= { what => {}, from => {} };
		$g->{what}{$_} = 1 for @what;
		$g->{from}{$from} = 1;
	}
	return if $armed;
	$armed = 1;
	Slim::Utils::Timers::setTimer(undef, Time::HiRes::time() + COALESCE_S, \&_flush);
}

sub _flush {
	return if Plugins::MallardHelper::Nested::later(\&_flush, COALESCE_S);
	$armed = 0;
	my %g = %pending; %pending = ();
	for my $id (sort keys %g) {
		my $ev = event(++$seq, $id, $g{$id});
		_send($ev);
		_diag('debug', "#$ev->{seq} " . (length $id ? $id : 'server') . ': ' . join(',', @{ $ev->{what} }) . ' (from ' . join(', ', @{ $ev->{from} }) . ") to " . (0 + keys %streams));
	}
}

sub _write {
	my ($s, $text) = @_;
	return 0 unless $s->{c}->connected;
	Slim::Web::HTTP::addHTTPResponse($s->{c}, $s->{r}, \$text, 0, 1);
	return 1;
}

sub _send {
	my $ev = shift;
	my %out = %$ev; delete $out{from};   # what made it is for the log only
	my $line = "id: $boot-$ev->{seq}\ndata: " . $JSON->encode(\%out) . "\n\n";
	for my $s (values %streams) { $s->{sent}++ if _write($s, $line) }
}

# The channel, held open (Api.pm's `__raw`). no-transform: a compressing proxy would hold its few bytes back.
sub stream {
	my ($httpClient, $response) = @_;
	my $who = _who($httpClient);
	if (keys %streams >= MAX_STREAMS) {
		_diag('warn', "refused $who: " . MAX_STREAMS . ' channels open already (the app polls instead)');
		$log->warn("mallard events: refused $who, " . MAX_STREAMS . ' open') if $log;
		$response->code(503);
		$response->content_type('application/json');
		my $body = '{"error":"too many event channels open","unavailable":true}';
		Slim::Web::HTTP::addHTTPResponse($httpClient, $response, \$body, 1, 0);
		return;
	}
	$response->code(200);
	$response->content_type('text/event-stream');
	$response->header('Cache-Control' => 'no-store, no-transform');
	$response->header('X-Accel-Buffering' => 'no');
	$response->header('Connection' => 'close');
	my $hello = "retry: 2000\n\nid: $boot-$seq\ndata: " . $JSON->encode({ hello => \1, boot => $boot, seq => 0 + $seq }) . "\n\n";
	Slim::Web::HTTP::addHTTPResponse($httpClient, $response, \$hello, 1, 1);
	$streams{$httpClient} = { c => $httpClient, r => $response, since => Time::HiRes::time(), sent => 0, who => $who };
	_diag('info', "opened by $who at #$seq (" . (0 + keys %streams) . ' open)');
	_ping();
}

sub _who {
	my $c = shift;
	my $ip = eval { $c->peerhost } // '?';
	my $ua = eval { $Plugins::MallardHelper::Api::REQUEST && $Plugins::MallardHelper::Api::REQUEST->header('User-Agent') } // '';
	my $kind = $ua =~ /Mallard|okhttp|Dalvik|Android.*wv/ ? 'Mallard' : $ua =~ /(Firefox|Edg|Chrome|Safari)/ ? "web ($1)" : 'a client';
	return "$kind at $ip";
}

# One timer for every channel, running while any is open.
sub _ping {
	return if $pinging || !%streams;
	$pinging = 1;
	Slim::Utils::Timers::setTimer(undef, Time::HiRes::time() + PING_S, sub {
		$pinging = 0;
		for my $s (values %streams) { _write($s, ": ping\n\n") }
		_ping();
	});
}

sub _gone {
	my $httpClient = shift;
	my $s = delete $streams{$httpClient} or return;
	_diag('info', sprintf('closed: %s after %.0f s, %d events (%d open)', $s->{who}, Time::HiRes::time() - $s->{since}, $s->{sent}, 0 + keys %streams));
}

1;
