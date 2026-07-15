# Packed 42 — App Overview

## What is Packed 42?

Packed 42 is a mobile app built for meal subscription and nutrition tracking. The core idea is simple: users subscribe to a meal plan, pick their meals for the week from a curated menu, receive their food, and track what they eat — all in one place. It layers social and community features on top to keep users engaged and accountable.

The app is designed primarily for the Brunei market (Firebase region: asia-southeast1, Brunei Standard Time).

---

## What the App is Trying to Achieve

### 1. Meal Subscription & Ordering
Users browse a menu of available meals and schedule their orders for the week. The app handles cart management, weekly order planning, and order submission. A quick-order flow is available for repeat or time-sensitive selections. Admins manage the menu catalogue and delivery logistics from within the app.

### 2. Nutrition Tracking
Members can log every meal they eat — whether it came from Packed 42 or not — with protein, carbs, and fat breakdowns. Photos can be attached to meal entries. The app includes smart meal suggestions to help users stay on target with their nutrition goals. Nutrition features are restricted to registered (non-guest) users.

### 3. Membership System
The app operates on a membership model. A Firebase Cloud Function handles monthly order resets and membership renewals automatically. Admins can view and manage member statuses directly from the admin dashboard.

### 4. Community & Social
Registered users get access to a community hub where they can:
- Post updates and share meals
- Add friends via friend codes
- Join challenges (fitness/nutrition-based goals)
- Browse and sign up for events
- See friend activity and status

Notifications (via Firebase Cloud Messaging) alert users to friend requests, meal reminders, and invitations.

### 5. Admin Tools
A built-in admin dashboard (role-gated) lets operators manage the entire service without leaving the app:
- Menu editor — add, edit, remove meals
- Order management — view and process orders
- Member management — track memberships and renewals
- User management — view registered users
- Delivery panel — manage delivery schedules
- Home image management — update hero/banner images
- Events & challenges admin — create and manage community content

---

## User Types

| Type | Access |
|---|---|
| Guest | Browse home feed, view menu (read-only) |
| Registered User | Full access: ordering, nutrition tracking, community hub |
| Admin | All of the above + admin dashboard |

---

## App Name & Branding

- **App name:** Packed 42
- **Package ID:** `packed42`
- **Primary colour:** Orange (`#FF7834` / `#E96011`)
- **Font:** Poppins (Google Fonts)
