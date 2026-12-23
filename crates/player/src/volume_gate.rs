//! Compuerta del volumen entre Velo y Spirc: a lo sumo un `SetVolume` en camino y los ecos
//! viejos no se muestran.
//!
//! Por qué: librespot-connect termina cada comando (también `SetVolume`) con un PUT del estado
//! Connect, que tarda cientos de milisegundos, y su canal de comandos no tiene límite. Un
//! arrastre mandaba un comando cada 16 ms: la cola crecía y luego Spirc iba repitiendo el
//! arrastre entero (el volumen subía y bajaba solo durante varios segundos).

use std::time::{Duration, Instant};

/// Spirc no confirma un valor igual al que ya tenía ni un comando recibido sin ser el
/// dispositivo activo: pasado este plazo la compuerta deja de esperarlo.
pub(crate) const ECHO_TIMEOUT: Duration = Duration::from_secs(3);

/// Qué hacer con un valor pedido por el usuario.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub(crate) enum Request {
    /// Mandarlo ahora a Spirc.
    Send(u16),
    /// Hay otro en camino: sale cuando vuelva su eco (solo el último).
    Wait,
    /// Spirc ya está en ese valor.
    Unchanged,
}

/// Qué hacer con un `VolumeChanged` de Spirc.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub(crate) struct Echo {
    /// Mostrarlo: es el valor vigente o un cambio de otro dispositivo.
    pub apply: bool,
    /// Siguiente valor que hay que mandar.
    pub send: Option<u16>,
}

#[derive(Debug)]
pub(crate) struct VolumeGate {
    /// Último valor que Spirc confirmó.
    confirmed: u16,
    /// Mandado y sin eco todavía.
    in_flight: Option<(u16, Instant)>,
    /// Lo último que pidió el usuario, mientras no esté confirmado.
    wanted: Option<u16>,
}

impl VolumeGate {
    pub fn new(confirmed: u16) -> Self {
        Self {
            confirmed,
            in_flight: None,
            wanted: None,
        }
    }

    /// Sin nada en camino, lo confirmado es lo que tiene el mezclador (Spirc no avisa de los
    /// cambios que recibe mientras este equipo no está activo).
    pub fn sync(&mut self, mixer: u16) {
        if self.in_flight.is_none() {
            self.confirmed = mixer;
        }
    }

    pub fn request(&mut self, volume: u16, now: Instant) -> Request {
        self.wanted = Some(volume);
        match self.in_flight {
            Some((_, at)) if now < at + ECHO_TIMEOUT => Request::Wait,
            None if volume == self.confirmed => {
                self.wanted = None;
                Request::Unchanged
            }
            _ => {
                self.in_flight = Some((volume, now));
                Request::Send(volume)
            }
        }
    }

    pub fn echo(&mut self, volume: u16, now: Instant) -> Echo {
        let mut echo = Echo {
            apply: false,
            send: None,
        };
        match self.in_flight {
            Some((sent, _)) if sent == volume => {
                self.confirmed = volume;
                self.in_flight = None;
                match self.wanted {
                    Some(wanted) if wanted != volume => {
                        self.in_flight = Some((wanted, now));
                        echo.send = Some(wanted);
                    }
                    _ => {
                        self.wanted = None;
                        echo.apply = true;
                    }
                }
            }
            // Spirc atiende en orden: lo que emita antes de nuestro eco lo pisa nuestro comando.
            Some((_, at)) if now < at + ECHO_TIMEOUT => {}
            // En reposo: otro dispositivo, o Spirc repitiendo su valor. Se muestra, no se reenvía.
            _ => {
                self.confirmed = volume;
                self.in_flight = None;
                self.wanted = None;
                echo.apply = true;
            }
        }
        echo
    }

    /// Momento en que vence la espera del eco.
    pub fn deadline(&self) -> Option<Instant> {
        self.in_flight.map(|(_, at)| at + ECHO_TIMEOUT)
    }

    /// Plazo vencido: el último valor pedido que todavía no ha salido.
    pub fn expire(&mut self, now: Instant) -> Option<u16> {
        let (sent, at) = self.in_flight?;
        if now < at + ECHO_TIMEOUT {
            return None;
        }
        self.in_flight = None;
        let wanted = self.wanted.filter(|wanted| *wanted != sent);
        match wanted {
            Some(wanted) => self.in_flight = Some((wanted, now)),
            None => self.wanted = None,
        }
        wanted
    }

    /// Spirc ya no recibe comandos: no queda nada en camino.
    pub fn abandon(&mut self) {
        self.in_flight = None;
        self.wanted = None;
    }

    /// Nada en camino ni pendiente.
    pub fn settled(&self) -> bool {
        self.in_flight.is_none() && self.wanted.is_none()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::VecDeque;

    /// Modelo de Spirc: atiende un comando cada vez, emite el eco al aplicarlo y queda ocupado
    /// lo que dura el PUT. Devuelve lo que se habría mostrado tras soltar y el tiempo de vaciado.
    fn drag(values: &[u16], put: Duration) -> (Vec<u16>, u16, usize, Duration) {
        const STEP: Duration = Duration::from_millis(16);
        let start = Instant::now();
        let mut gate = VolumeGate::new(10);
        let mut queue: VecDeque<u16> = VecDeque::new();
        let (mut spirc, mut busy_until, mut backlog) = (10_u16, start, 0_usize);
        let released = start + STEP * values.len() as u32;
        let (mut shown_after_release, mut ms) = (Vec::new(), 0_u32);
        let mut drained = released;
        while ms < 120_000 {
            let now = start + Duration::from_millis(u64::from(ms));
            if ms % 16 == 0
                && let Some(&v) = values.get((ms / 16) as usize)
                && let Request::Send(send) = gate.request(v, now)
            {
                queue.push_back(send);
            }
            if gate.deadline().is_some_and(|at| now >= at)
                && let Some(send) = gate.expire(now)
            {
                queue.push_back(send);
            }
            backlog = backlog.max(queue.len());
            if now >= busy_until
                && let Some(v) = queue.pop_front()
            {
                spirc = v;
                busy_until = now + put;
                drained = now;
                let echo = gate.echo(v, now);
                if echo.apply && now > released {
                    shown_after_release.push(v);
                }
                queue.extend(echo.send);
            }
            ms += 1;
        }
        let drain = drained.saturating_duration_since(released);
        (shown_after_release, spirc, backlog, drain)
    }

    #[test]
    fn a_long_drag_over_a_slow_put_never_replays_old_values() {
        // Dos segundos arrastrando arriba y abajo con un PUT de 250 ms.
        let values: Vec<u16> = (20..=80).chain((40..=79).rev()).collect();
        let (shown, spirc, backlog, drain) = drag(&values, Duration::from_millis(250));
        assert_eq!(spirc, 40, "Spirc termina en el valor del usuario");
        assert!(backlog <= 1, "cola de Spirc: {backlog} comandos");
        assert!(drain <= Duration::from_millis(600), "vaciado: {drain:?}");
        assert!(
            shown.iter().all(|v| *v == 40),
            "ecos viejos mostrados tras soltar: {shown:?}"
        );
    }

    #[test]
    fn the_user_value_wins_while_it_is_on_its_way_and_remote_changes_show_when_idle() {
        let now = Instant::now();
        let mut gate = VolumeGate::new(10);
        assert_eq!(gate.request(50, now), Request::Send(50));
        assert_eq!(gate.request(60, now), Request::Wait);
        assert_eq!(gate.request(70, now), Request::Wait);
        // Un valor ajeno anterior a nuestro comando queda pisado por él.
        assert_eq!(
            gate.echo(33, now),
            Echo {
                apply: false,
                send: None
            }
        );
        assert_eq!(
            gate.echo(50, now),
            Echo {
                apply: false,
                send: Some(70)
            }
        );
        assert_eq!(
            gate.echo(70, now),
            Echo {
                apply: true,
                send: None
            }
        );
        assert!(gate.deadline().is_none(), "en reposo no queda timer");
        // Otro dispositivo cambia el volumen: se refleja y no se reenvía nada.
        assert_eq!(
            gate.echo(25, now),
            Echo {
                apply: true,
                send: None
            }
        );
        assert_eq!(gate.request(25, now), Request::Unchanged);
    }

    #[test]
    fn a_missing_echo_releases_the_gate_and_still_delivers_the_last_value() {
        let now = Instant::now();
        let mut gate = VolumeGate::new(10);
        assert_eq!(gate.request(50, now), Request::Send(50));
        assert_eq!(gate.request(60, now), Request::Wait);
        assert_eq!(gate.expire(now), None, "todavía no vence");
        let late = now + ECHO_TIMEOUT;
        assert_eq!(gate.expire(late), Some(60));
        assert_eq!(gate.expire(late + ECHO_TIMEOUT), None);
        assert!(gate.deadline().is_none());
        assert_eq!(
            gate.echo(20, late),
            Echo {
                apply: true,
                send: None
            }
        );
    }
}
