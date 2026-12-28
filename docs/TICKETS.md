# Support tickets

The ticket window in the HopToDesk app talks to the dashboard the device is linked to. This server implements the calls it makes: submitTicket, getBranding, getMyTickets, getCustomerConversation, getAttachments, addCustomerReply and customerUploadAttachment. They are served on /api and, except for submitTicket, require the device key.

## Settings

Open Tickets, Settings (needs the tickets.settings permission, unrestricted admins only).

| Setting | Limit | What it does |
| --- | --- | --- |
| Company name | 100 characters | Shown in the client's ticket window. |
| Support email | 200 characters | Shown in the client's ticket window. |
| Phone number | 50 characters | Shown in the client's ticket window. |
| Retention (days) | 0 to 3650 | Tickets and their messages not updated for this long are deleted. 0 keeps them forever. The check runs at start and every 6 hours. |
| Webhook | see below | Optional notification of ticket events. |

## Delivery

Tickets and messages are always stored in the server database, because the client lists them under My Tickets and shows replies from there. On top of that you can switch on a webhook in Tickets, Settings:

- Events: ticket.created, ticket.customer_reply, ticket.staff_reply, ticket.status_changed.
- Body: JSON with event, at, ticket, device and message, or a text message of the form {text} for Slack style endpoints.
- Signature: when a secret is set, the X-Signature header carries sha256= followed by the HMAC-SHA256 of the raw body.
- Delivery: up to three attempts, ten seconds each, with a 2 and then 4 second pause. Results are recorded in the audit table as `webhook`. The Test button sends one `ticket.test` message.

Replies written on the Tickets page are pushed to the device (ticket:reply and ticket:status) so its ticket window refreshes. A customer reply on a resolved or closed ticket reopens it.

## Branding

getBranding returns the company name, support email and phone number saved in Settings. The ticket window shows them as the contact for tickets.

## Limits

- Subject 200 characters, description 10000, a reply 5000, priority one of low, medium, high or urgent (anything else becomes medium).
- Statuses: open, in_progress, resolved and closed.
- A device can raise at most 10 tickets per hour.

## Limits of this version

- Attachments are refused with a message, because the client encrypts files before upload and the algorithm is not yet implemented here.
- The client label mapping for statuses has not been checked.
- Email delivery is not implemented.
- submitTicket works with or without a device key. When a key is sent it must be correct. Without one, the ticket is accepted for any known device ID of the right account. The audit entry says whether the key was verified or not sent.
