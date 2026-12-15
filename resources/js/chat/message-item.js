export function createMessageItemRenderer({
	me,
	partner,
	state,
	isImg,
	el,
	esc,
	fileIcon,
	fmtDur,
	fmtSize,
	linkify,
	fmtTime,
	tickHTML,
	openLightbox,
	toast,
}) {
	const isMine = (message) => message.sender_type === me.type && Number(message.sender_id) === Number(me.id);
	const pauseOthers = (except) => {
		if (state.activeAudio && state.activeAudio !== except) state.activeAudio.pause();
	};
	const requestDate = (value) => {
		if (!value) return '';
		const [year, month, day] = String(value).split('-').map(Number);
		return new Date(year, month - 1, day).toLocaleDateString('en-GB', {
			weekday: 'short',
			day: '2-digit',
			month: 'short',
		});
	};

	const clarificationCard = (message) => {
		const request = message.clarification;
		const card = el('section', 'cm-clarification');
		const head = el('div', 'cm-clarification-head');
		const icon = el('i', 'fa-regular fa-circle-question');
		const title = el('strong', '', 'Clarification request');
		const week = el('span', 'cm-clarification-week', `Week ${request.week}`);
		head.append(icon, title, week);
		card.appendChild(head);
		card.appendChild(el('p', 'cm-clarification-help', 'Please add what you worked on, the tools you used, and your own contribution.'));

		(request.entries || []).forEach((entry) => {
			const row = el('div', 'cm-clarification-entry');
			const date = el('span', 'cm-clarification-date', requestDate(entry.date));
			const entryId = Number(entry.entry_id);
			const quote = el(me.role === 'student' && Number.isFinite(entryId) ? 'a' : 'span', 'cm-clarification-quote');
			quote.textContent = `“${entry.quote || ''}”`;
			if (quote.tagName === 'A') {
				quote.href = `/student/logbook/edit/${entryId}?week=${Number(request.week)}`;
				quote.title = 'Open this entry in the logbook';
			}
			const status = entry.status === 'updated' ? 'Updated' : entry.status === 'unavailable' ? 'Unavailable' : 'Open';
			const badge = el('span', `cm-clarification-status ${entry.status || 'open'}`, status);
			row.append(date, quote, badge);
			card.appendChild(row);
		});

		if (request.attendance) {
			const attendance = el('div', 'cm-clarification-entry');
			attendance.append(
				el('span', 'cm-clarification-date', '<i class="fa-regular fa-calendar-xmark"></i>'),
				el('span', 'cm-clarification-quote', 'Which days were you at the company?'),
				el('span', 'cm-clarification-status attendance', 'Attendance'),
			);
			card.appendChild(attendance);
		}

		card.appendChild(el('div', 'cm-clarification-footer', `◷ Reply by ${request.reply_by_label || request.reply_by || ''}`));
		return card;
	};

	const audioNode = (attachment) => {
		const wrap = el('div', 'cm-audio');
		const btn = el('button', 'cm-play', '<i class="fa-solid fa-play"></i>');
		btn.type = 'button';
		btn.setAttribute('aria-label', 'Play voice message');
		const bar = el('div', 'cm-bar');
		const fill = el('i');
		bar.appendChild(fill);
		const dur = el('span', 'cm-dur', fmtDur(attachment.duration));
		let audio = null;
		const total = () => (audio && isFinite(audio.duration) && audio.duration > 0 ? audio.duration : (attachment.duration || 1));

		btn.addEventListener('click', () => {
			if (! audio) {
				audio = new Audio(attachment.url);
				audio.preload = 'metadata';
				audio.addEventListener('timeupdate', () => {
					fill.style.width = `${Math.min(100, (audio.currentTime / total()) * 100)}%`;
					dur.textContent = fmtDur(audio.currentTime);
				});
				audio.addEventListener('ended', () => {
					btn.innerHTML = '<i class="fa-solid fa-play"></i>';
					fill.style.width = '0';
					dur.textContent = fmtDur(attachment.duration);
				});
				audio.addEventListener('pause', () => {
					btn.innerHTML = '<i class="fa-solid fa-play"></i>';
				});
				audio.addEventListener('play', () => {
					btn.innerHTML = '<i class="fa-solid fa-pause"></i>';
				});
			}
			if (audio.paused) {
				pauseOthers(audio);
				state.activeAudio = audio;
				audio.play().catch(() => toast('Could not play this voice message.'));
			} else {
				audio.pause();
			}
		});
		bar.addEventListener('click', (event) => {
			if (! audio) return;
			const rect = bar.getBoundingClientRect();
			audio.currentTime = ((event.clientX - rect.left) / rect.width) * total();
		});
		wrap.append(btn, bar, dur);

		return wrap;
	};

	return (message) => {
		const mine = isMine(message);
		const row = el('div', `cm-row ${mine ? 'cm-me' : 'cm-them'} ${message.type === 'clarification' ? 'cm-request-row' : ''}`);
		row.dataset.id = message.message_id;

		if (! mine) row.appendChild(el('div', `cm-avatar cm-tone-${partner.tone}`, esc(partner.initials)));

		const bubble = el('div', 'cm-bubble');
		const attachment = message.attachment;

		if (message.deleted) {
			bubble.classList.add('cm-deleted');
			bubble.appendChild(el('span', 'cm-del-text', '<i class="fa-solid fa-ban"></i> This message was deleted'));
		} else if (message.type === 'clarification' && message.clarification) {
			if (message.message) {
				const text = el('div', 'cm-text');
				linkify(message.message, text);
				bubble.appendChild(text);
			}
			bubble.appendChild(clarificationCard(message));
		} else {
			if (attachment && isImg(message)) {
				const img = el('img', 'cm-img');
				img.src = attachment.url;
				img.alt = attachment.name || 'Photo';
				img.loading = 'lazy';
				img.addEventListener('click', () => openLightbox(attachment));
				bubble.appendChild(img);
			} else if (attachment && message.type === 'audio') {
				bubble.appendChild(audioNode(attachment));
			} else if (attachment) {
				const [icon, color] = fileIcon(attachment.name, attachment.mime);
				const file = el('a', 'cm-file');
				file.href = attachment.url;
				file.target = '_blank';
				file.rel = 'noopener noreferrer';
				file.innerHTML = `<span class="cm-file-ic"><i class="fa-solid ${icon}" style="color:${color}"></i></span>`;
				const info = el('span', 'cm-file-info');
				const name = el('b');
				name.textContent = attachment.name || 'File';
				const size = el('small', '', `${fmtSize(attachment.size)}${attachment.size ? ' · ' : ''}Tap to open`);
				info.append(name, size);
				file.appendChild(info);
				bubble.appendChild(file);
			}
			if (message.message) {
				const text = el('div', 'cm-text');
				linkify(message.message, text);
				bubble.appendChild(text);
			}
			if (message.pending && attachment) bubble.appendChild(el('div', 'cm-prog', '<i></i>'));
		}

		const meta = el('div', 'cm-meta');
		meta.appendChild(el('span', 'cm-time', fmtTime(message.created_at_iso)));
		if (mine && ! message.deleted) {
			meta.appendChild(el('span', 'cm-tick', tickHTML(message)));
			if (message.type === 'clarification') {
				meta.appendChild(el('span', 'cm-delivery', message.read_at ? 'Seen' : 'Delivered'));
			}
		}
		bubble.appendChild(meta);

		if (message.failed) {
			const status = message.savedLocally
				? (message.autoRetry === false
					? 'Saved on this device. Tap Retry to try again.'
					: 'Saved on this device. Will retry when online.')
				: 'Not sent. Keep this page open or copy the message before refreshing.';
			const failure = el('div', 'cm-failrow', `<span>${status}</span> <button type="button" data-act="retry">Retry</button> <button type="button" data-act="discard">Discard</button>`);
			bubble.appendChild(failure);
		}

		if (! message.pending && ! message.failed) {
			const more = el('button', 'cm-more', '<i class="fa-solid fa-chevron-down"></i>');
			more.type = 'button';
			more.setAttribute('aria-label', 'Message options');
			more.addEventListener('click', () => openSheet(String(message.message_id)));
			bubble.appendChild(more);
		}

		row.appendChild(bubble);

		return row;
	};
}
