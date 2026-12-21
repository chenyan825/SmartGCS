.pragma library

function escapeHtml(s) {
    if (!s) return "";
    return String(s)
        .replace(/&/g, "&amp;")
        .replace(/</g, "&lt;")
        .replace(/>/g, "&gt;")
        .replace(/"/g, "&quot;");
}

function renderInline(raw) {
    if (!raw) return "";
    // Protect inline code spans first
    var codes = [];
    var text = raw.replace(/`([^`]+)`/g, function(_, code) {
        var idx = codes.length;
        codes.push(
            '<span style="font-family:Consolas,monospace;color:#93C5FD;background-color:#1E293B;font-size:12px;">&nbsp;' +
            escapeHtml(code) + '&nbsp;</span>'
        );
        return "\x00CODE" + idx + "\x00";
    });

    text = escapeHtml(text);

    // Links: [label](url)
    text = text.replace(/\[([^\]]+)\]\((https?:\/\/[^\s)]+)\)/g,
        '<a href="$2" style="color:#60A5FA;text-decoration:none;">$1</a>');

    // Bold + italic, bold, italic, strikethrough
    text = text.replace(/\*\*\*([^*]+)\*\*\*/g, '<b style="color:#F1F5F9;"><i>$1</i></b>');
    text = text.replace(/\*\*([^*]+)\*\*/g, '<b style="color:#F1F5F9;">$1</b>');
    text = text.replace(/__([^_]+)__/g, '<b style="color:#F1F5F9;">$1</b>');
    text = text.replace(/\*([^*\n]+)\*/g, '<i>$1</i>');
    text = text.replace(/~~([^~]+)~~/g, '<s style="color:#76839A;">$1</s>');

    // Restore inline code spans
    text = text.replace(/\x00CODE(\d+)\x00/g, function(_, i) {
        return codes[Number(i)];
    });
    return text;
}

function splitTableRow(line) {
    var s = line.trim();
    if (s.charAt(0) === "|") s = s.slice(1);
    if (s.charAt(s.length - 1) === "|") s = s.slice(0, -1);
    var parts = s.split("|");
    var out = [];
    for (var i = 0; i < parts.length; i++) {
        out.push(parts[i].trim());
    }
    return out;
}

function isTableSeparator(line) {
    var s = line.trim();
    if (s.indexOf("|") === -1 || s.indexOf("-") === -1) return false;
    return /^\|?\s*:?-{2,}:?\s*(\|\s*:?-{2,}:?\s*)+\|?$/.test(s);
}

function parseTableAlignments(sepLine) {
    var cols = splitTableRow(sepLine);
    var aligns = [];
    for (var i = 0; i < cols.length; i++) {
        var c = cols[i];
        var left = c.charAt(0) === ":";
        var right = c.charAt(c.length - 1) === ":";
        if (left && right) aligns.push("center");
        else if (right) aligns.push("right");
        else aligns.push("left");
    }
    return aligns;
}

function toRichHtml(markdown) {
    if (!markdown) return "";
    var src = String(markdown).replace(/\r\n/g, "\n").replace(/\r/g, "\n");
    var lines = src.split("\n");
    var out = [];
    var i = 0;
    var inCode = false;
    var codeLang = "";
    var codeLines = [];

    function flushParagraph(buf) {
        if (buf.length === 0) return;
        var joined = [];
        for (var k = 0; k < buf.length; k++) {
            joined.push(renderInline(buf[k]));
        }
        out.push('<p style="margin-top:4px;margin-bottom:6px;line-height:145%;color:#CBD5E1;">' + joined.join("<br/>") + "</p>");
        buf.length = 0;
    }

    var para = [];

    while (i < lines.length) {
        var line = lines[i];
        var trimmed = line.trim();

        // Fenced code blocks
        if (trimmed.indexOf("```") === 0) {
            flushParagraph(para);
            if (!inCode) {
                inCode = true;
                codeLang = trimmed.slice(3).trim();
                codeLines = [];
            } else {
                inCode = false;
                var hdr = codeLang
                    ? '<div style="color:#7F8CA3;font-size:10px;font-family:Consolas,monospace;margin-bottom:3px;">' + escapeHtml(codeLang) + "</div>"
                    : "";
                out.push(
                    '<table width="100%" cellspacing="0" cellpadding="8" style="background-color:#0B0E14;border:1px solid #263042;margin-top:6px;margin-bottom:8px;">' +
                    '<tr><td style="font-family:Consolas,monospace;font-size:12px;color:#A5D6FF;white-space:pre-wrap;">' +
                    hdr + escapeHtml(codeLines.join("\n")) +
                    "</td></tr></table>"
                );
                codeLang = "";
                codeLines = [];
            }
            i++;
            continue;
        }
        if (inCode) {
            codeLines.push(line);
            i++;
            continue;
        }

        // Blank line
        if (trimmed.length === 0) {
            flushParagraph(para);
            i++;
            continue;
        }

        // Horizontal rule
        if (/^(-{3,}|\*{3,}|_{3,})$/.test(trimmed)) {
            flushParagraph(para);
            out.push('<hr style="border:0;height:1px;background-color:#283244;margin:8px 0;"/>');
            i++;
            continue;
        }

        // Headings (# .. ####)
        var hMatch = /^(#{1,4})\s+(.+)$/.exec(trimmed);
        if (hMatch) {
            flushParagraph(para);
            var lvl = hMatch[1].length;
            var sizes = { 1: 16, 2: 14, 3: 13, 4: 13 };
            var px = sizes[lvl] || 13;
            out.push(
                '<div style="font-size:' + px + 'px;font-weight:bold;color:#F1F5F9;margin-top:10px;margin-bottom:5px;">' +
                renderInline(hMatch[2]) +
                "</div>"
            );
            i++;
            continue;
        }

        // GFM Table
        if (line.indexOf("|") !== -1 && (i + 1) < lines.length && isTableSeparator(lines[i + 1])) {
            flushParagraph(para);
            var headers = splitTableRow(line);
            var aligns = parseTableAlignments(lines[i + 1]);
            i += 2;
            var rows = [];
            while (i < lines.length && lines[i].trim().length > 0 && lines[i].indexOf("|") !== -1) {
                rows.push(splitTableRow(lines[i]));
                i++;
            }
            var thHtml = "<tr>";
            for (var c = 0; c < headers.length; c++) {
                var al = aligns[c] || "left";
                thHtml += '<th align="' + al + '" style="background-color:#1B2433;color:#F1F5F9;font-size:12px;font-weight:bold;padding:5px 8px;border:1px solid #2B3648;">' +
                          renderInline(headers[c]) + "</th>";
            }
            thHtml += "</tr>";

            var tbHtml = "";
            for (var r = 0; r < rows.length; r++) {
                var bg = (r % 2 === 1) ? "#161C27" : "#121720";
                tbHtml += "<tr>";
                for (var cc = 0; cc < headers.length; cc++) {
                    var cellText = cc < rows[r].length ? rows[r][cc] : "";
                    var cal = aligns[cc] || "left";
                    tbHtml += '<td align="' + cal + '" style="background-color:' + bg + ';color:#CBD5E1;font-size:12px;padding:5px 8px;border:1px solid #263042;">' +
                              renderInline(cellText) + "</td>";
                }
                tbHtml += "</tr>";
            }
            out.push(
                '<table width="100%" cellspacing="0" cellpadding="0" style="border-collapse:collapse;margin-top:6px;margin-bottom:8px;">' +
                thHtml + tbHtml + "</table>"
            );
            continue;
        }

        // Blockquote
        if (trimmed.indexOf("> ") === 0 || trimmed === ">") {
            flushParagraph(para);
            var qLines = [];
            while (i < lines.length && (lines[i].trim().indexOf("> ") === 0 || lines[i].trim() === ">")) {
                qLines.push(renderInline(lines[i].trim().replace(/^>\s?/, "")));
                i++;
            }
            out.push(
                '<table width="100%" cellspacing="0" cellpadding="0" style="margin-top:5px;margin-bottom:7px;"><tr>' +
                '<td width="3" style="background-color:#3B82F6;"></td>' +
                '<td style="background-color:#18202D;color:#BFDBFE;padding:6px 9px;font-size:12px;">' +
                qLines.join("<br/>") + "</td></tr></table>"
            );
            continue;
        }

        // Bullet list (- / *)
        if (/^[-*+]\s+/.test(trimmed)) {
            flushParagraph(para);
            var ulItems = [];
            while (i < lines.length && /^\s*[-*+]\s+/.test(lines[i])) {
                var indent = lines[i].match(/^\s*/)[0].length;
                var itemTxt = lines[i].trim().replace(/^[-*+]\s+/, "");
                var padLeft = indent >= 2 ? 22 : 10;
                ulItems.push(
                    '<tr><td width="' + padLeft + '"></td>' +
                    '<td width="12" valign="top" style="color:#60A5FA;font-size:12px;">•</td>' +
                    '<td style="color:#CBD5E1;font-size:12px;padding-bottom:3px;line-height:145%;">' +
                    renderInline(itemTxt) + "</td></tr>"
                );
                i++;
            }
            out.push('<table width="100%" cellspacing="0" cellpadding="0" style="margin-top:3px;margin-bottom:6px;">' + ulItems.join("") + "</table>");
            continue;
        }

        // Numbered list
        if (/^\d+\.\s+/.test(trimmed)) {
            flushParagraph(para);
            var olItems = [];
            while (i < lines.length && /^\s*\d+\.\s+/.test(lines[i])) {
                var m = lines[i].trim().match(/^(\d+\.)\s+(.+)$/);
                olItems.push(
                    '<tr><td width="6"></td>' +
                    '<td width="20" valign="top" style="color:#60A5FA;font-size:12px;font-weight:bold;">' + m[1] + "</td>" +
                    '<td style="color:#CBD5E1;font-size:12px;padding-bottom:3px;line-height:145%;">' +
                    renderInline(m[2]) + "</td></tr>"
                );
                i++;
            }
            out.push('<table width="100%" cellspacing="0" cellpadding="0" style="margin-top:3px;margin-bottom:6px;">' + olItems.join("") + "</table>");
            continue;
        }

        para.push(line);
        i++;
    }

    flushParagraph(para);
    if (inCode && codeLines.length > 0) {
        out.push(
            '<table width="100%" cellspacing="0" cellpadding="8" style="background-color:#0B0E14;border:1px solid #263042;margin-top:6px;margin-bottom:8px;">' +
            '<tr><td style="font-family:Consolas,monospace;font-size:12px;color:#A5D6FF;white-space:pre-wrap;">' +
            escapeHtml(codeLines.join("\n")) +
            "</td></tr></table>"
        );
    }

    return '<div style="font-family:\'Microsoft YaHei UI\',\'Segoe UI\',sans-serif;font-size:13px;color:#CBD5E1;">' +
           out.join("") + "</div>";
}
