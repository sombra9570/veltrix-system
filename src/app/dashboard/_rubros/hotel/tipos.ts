// Hotel: tipos de la pantalla y errores de la base traducidos.
import { friendlyError, type ErrorRule, type Translate } from '../../_nucleo/datos/errores';

export type Perms = Record<string, boolean>;
export type HotelBranch = { id: string; name: string; company: string; today: string; country: string; currency: string; perms: Perms };
export type HkStatus = 'dirty' | 'clean' | 'inspected' | 'out_of_service';
export type RoomType = { id: string; name: string; capacity: number; rate: number; rooms: number };
export type Room = {
  id: string; number: string; floor: string | null; type_id: string; type: string; capacity: number; rate: number;
  hk_status: HkStatus; hk_note: string | null; hk_at: string | null; hk_by: string | null; occupied: boolean;
};
export type Setup = { types: RoomType[]; rooms: Room[]; perms: Perms };
export type StayStatus = 'reserved' | 'in_house' | 'checked_out' | 'cancelled' | 'no_show';
export type Channel = 'walk_in' | 'phone' | 'message' | 'web' | 'agency';
export const CHANNELS: Channel[] = ['walk_in', 'phone', 'message', 'web', 'agency'];
export type BoardStay = {
  id: string; room_id: string; status: StayStatus; arrival: string; departure: string; guest: string;
  adults: number; children: number; channel: Channel; deposit: number;
};
export type TodayStay = {
  id: string; room: string; room_id: string; hk_status: HkStatus; status: StayStatus; arrival: string; departure: string;
  guest: string; phone: string | null; adults: number; children: number; deposit: number; balance: number | null;
};
export type Guest = {
  id?: string; full_name: string; doc_type: 'ci' | 'passport' | 'dni' | 'other'; doc_number: string; nationality: string;
  birth_date?: string | null; profession?: string | null; origin?: string | null; destination?: string | null; phone?: string | null;
  is_primary?: boolean;
};
export const DOC_TYPES: Guest['doc_type'][] = ['ci', 'passport', 'dni', 'other'];
export type StayDetail = {
  stay: {
    id: string; branch_id: string; room_id: string; customer_id: string; order_id: string; status: StayStatus;
    arrival: string; departure: string; adults: number; children: number; rate: number; channel: Channel; notes: string | null;
    cancel_reason: string | null;
  };
  room: { id: string; number: string; type: string; hk_status: HkStatus };
  customer: { id: string; name: string; phone: string | null };
  guests: Guest[];
  deposits: { id: string; method: string; amount: number; at: string; receipt_no: number | null; refunded: boolean }[];
  lines: { id: string; description: string; qty: number; price: number; total: number; at: string }[];
  orders: { id: string; ticket_no: number | null; type: string; total: number; at: string; receipt_no: number | null }[];
  nights: number; lodging: number; charges: number; deposit: number; balance: number | null;
  order_status: string; receipt_no: number | null; currency: string; perms: Perms;
};
export type ChargeableOrder = { id: string; ticket_no: number | null; total: number; at: string; type: string; label: string | null };

/** Suma días a una fecha AAAA-MM-DD sin pasar por la zona horaria del equipo */
export function plusDays(d: string, n: number): string {
  const [y, m, day] = d.split('-').map(Number);
  const x = new Date(Date.UTC(y, m - 1, day + n));
  return x.toISOString().slice(0, 10);
}
export const nightsBetween = (a: string, b: string) => Math.round((Date.parse(b) - Date.parse(a)) / 86400000);

const HOTEL_ERRORS: ErrorRule[] = [
  { match: 'HOTEL_OFF', key: 'hotel.e.off' },
  { match: 'ROOM_TYPE_NAME', key: 'hotel.e.typeName' },
  { match: 'ROOM_TYPE_EXISTS', key: 'hotel.e.typeExists' },
  { match: 'ROOM_TYPE_IN_USE', key: 'hotel.e.typeInUse' },
  { match: 'ROOM_TYPE_NOT_FOUND', key: 'hotel.e.typeNotFound' },
  { match: 'ROOM_NUMBER', key: 'hotel.e.roomNumber' },
  { match: 'ROOM_EXISTS', key: 'hotel.e.roomExists' },
  { match: 'ROOM_HAS_STAYS', key: 'hotel.e.roomHasStays' },
  { match: 'ROOM_NOT_FOUND', key: 'hotel.e.roomNotFound' },
  { match: 'ROOM_TAKEN', key: 'hotel.e.roomTaken' },
  { match: 'ROOM_OUT_OF_SERVICE', key: 'hotel.e.roomOos' },
  { match: 'ROOM_NOT_READY', key: 'hotel.e.roomNotReady' },
  { match: 'ROOM_NOT_CLEAN', key: 'hotel.e.roomNotClean' },
  { match: 'ROOM_OOS_NOTE', key: 'hotel.e.oosNote' },
  { match: 'ROOM_OCCUPIED', key: 'hotel.e.roomOccupied' },
  { match: 'ROOM_STATUS', key: 'err.invalidData' },
  { match: 'STAY_DATES', key: 'hotel.e.dates' },
  { match: 'STAY_PAST', key: 'hotel.e.past' },
  { match: 'STAY_GUEST_NAME', key: 'hotel.e.guestName' },
  { match: 'STAY_NOT_TODAY', key: 'hotel.e.notToday' },
  { match: 'STAY_CLOSED', key: 'hotel.e.closed' },
  { match: 'STAY_NOT_IN_HOUSE', key: 'hotel.e.notInHouse' },
  { match: 'STAY_NOT_RESERVED', key: 'hotel.e.notReserved' },
  { match: 'STAY_NOT_CHECKED_OUT', key: 'hotel.e.notCheckedOut' },
  { match: 'STAY_NOT_FOUND', key: 'hotel.e.stayNotFound' },
  { match: 'GUEST_REQUIRED', key: 'hotel.e.guestRequired' },
  { match: 'GUEST_INCOMPLETE', key: 'hotel.e.guestIncomplete' },
  { match: 'CHARGE_DESCRIPTION', key: 'hotel.e.chargeDescription' },
  { match: 'CHARGE_NOT_FOUND', key: 'hotel.e.chargeNotFound' },
  { match: 'ORDER_NOT_CHARGEABLE', key: 'hotel.e.orderNotChargeable' },
  { match: 'FOLIO_EMPTY', key: 'hotel.e.folioEmpty' },
  { match: 'DEPOSIT_EXCEEDS', key: 'hotel.e.depositExceeds' },
  { match: /Producto no disponible/i, key: 'hotel.e.product' },
  { match: /turno de caja abierto/i, key: 'cash.needShift' },
  { match: /excede/i, key: 'cash.exceeds' },
  { match: /Monto inválido|Precio inválido|Cantidad inválida/i, key: 'cash.invalidAmount' },
  { match: /Rango de fechas/i, key: 'hotel.e.dates' },
  { match: /Cliente inexistente/i, key: 'hotel.e.guestName' },
];
export const hotelError = (msg: string, t: Translate) => friendlyError(msg, t, HOTEL_ERRORS);
